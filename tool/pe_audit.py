#!/usr/bin/env python3
"""静态 PE 导入表审计工具（纯标准库）。

遍历 dist/ 下所有 *.exe / *.dll（含 dist/player/qml/**、platforms/、tls/），
解析 PE 的普通导入表 (DataDirectory[1]) 与延迟导入表 (DataDirectory[13])，
确认每个被导入的 DLL 要么是公认的 Windows 系统 DLL，要么已经随包提供。
Vulkan Loader 与 VC++ CRT 一律不进白名单，缺一个就报 MISSING_RUNTIME_DLL，
这样能一次同时抓出「干净 Windows 上播放器起不来」的两类缺口：

  * libmpv-2.dll 的 PE 普通导入表硬依赖 vulkan-1.dll（加载期即需，延迟导入
    目录为空，与 vo / gpu-context 设置无关），dist/player/ 里必须放；
  * dist/sealplayer.exe 与 dist/player/sealPlayer-player.exe 都动态导入
    MSVCP140.dll / VCRUNTIME140.dll / VCRUNTIME140_1.dll，而两个 exe 各自
    以自身所在目录为 DLL 搜索起点，dist/player/ 不会回退到 dist/，
    所以两个目录都必须放这三个基础 CRT。

另外解析 PE 版本资源 (.rsrc / RT_VERSION)，按 --expect-qt /
--expect-openssl 断言 Qt6Core.dll / Qt6Quick.dll 与 libcrypto-3-x64.dll /
libssl-3-x64.dll 的 FileVersion 前缀，升级工具链后据此硬校验。

单独运行：
    python tool/pe_audit.py dist --expect-qt 6.11 --expect-openssl 3.5
"""

import argparse
import os
import struct
import sys


# --- 系统 DLL 白名单 -------------------------------------------------------
# 只列「Windows 自带、无需随包」的 DLL。凡可能由构建工具链带进来的运行时
# DLL（Vulkan / VC CRT / Qt / OpenSSL 等）一律不在这里。
SYSTEM_DLL_WHITELIST = {
    # 基线（常见 Win32 / 系统组件）
    "kernel32.dll", "kernelbase.dll", "user32.dll", "gdi32.dll", "advapi32.dll",
    "shell32.dll", "ole32.dll", "oleaut32.dll", "ws2_32.dll", "crypt32.dll",
    "winmm.dll", "shlwapi.dll", "version.dll", "imm32.dll", "comdlg32.dll",
    "winspool.drv", "setupapi.dll", "cfgmgr32.dll", "propsys.dll", "dwmapi.dll",
    "uxtheme.dll", "d3d11.dll", "dxgi.dll", "d3dcompiler_47.dll", "ntdll.dll",
    "msvcrt.dll", "wintrust.dll", "bcrypt.dll", "ncrypt.dll", "rpcrt4.dll",
    "secur32.dll", "shcore.dll", "d2d1.dll", "dwrite.dll",
    # 按当前 dist/ 实际遇见的导入补足（109 个 PE 的导入表统计）
    "authz.dll", "avicap32.dll", "avrt.dll", "bcryptprimitives.dll",
    "comctl32.dll", "d3d12.dll", "d3d9.dll", "dnsapi.dll", "imagehlp.dll",
    "iphlpapi.dll", "jvm.dll", "mpr.dll", "netapi32.dll", "normaliz.dll",
    "oleacc.dll", "opengl32.dll", "psapi.dll", "uiautomationcore.dll",
    "userenv.dll", "winhttp.dll", "wldap32.dll", "wtsapi32.dll",
    "dbghelp.dll",  # flutter_windows.dll 的延迟导入（崩溃符号化），系统自带
    # Windows 自带的 ICU（Win10 1903+ 收件箱组件）。Qt 6.11 的 Qt6Core.dll
    # 导入 icuuc.dll；windeployqt 明确 "Skipping system library"，无需随包。
    "icuuc.dll", "icuin.dll", "icudt.dll",
}

# Windows API Set / UCRT 的 DLL 名，一律视为系统提供。
SYSTEM_DLL_PREFIXES = ("api-ms-win-", "ext-ms-win-")

# --- 运行时 DLL 黑名单 -----------------------------------------------------
# 这些 DLL 永远不进白名单：只有真正随包（放在导入者自己的 DLL 搜索目录）
# 才算合法，否则 MISSING_RUNTIME_DLL。
RUNTIME_DLL_EXACT = {
    "vulkan-1.dll",
    "msvcp140.dll", "vcruntime140.dll", "vcruntime140_1.dll",
    "concrt140.dll", "vccorlib140.dll", "vcruntime140_threads.dll",
}
RUNTIME_DLL_PREFIXES = ("msvcp140_",)  # msvcp140_1/2/_atomic_wait/_codecvt_ids


def is_system_dll(name):
    n = name.lower()
    return n in SYSTEM_DLL_WHITELIST or n.startswith(SYSTEM_DLL_PREFIXES)


def is_runtime_dll(name):
    n = name.lower()
    if n in RUNTIME_DLL_EXACT:
        return True
    return any(n.startswith(p) for p in RUNTIME_DLL_PREFIXES)


class PEError(Exception):
    """PE 结构异常。"""


def _u16(data, off):
    if off + 2 > len(data):
        raise PEError("文件在偏移 %d 处被截断" % off)
    return struct.unpack_from("<H", data, off)[0]


def _u32(data, off):
    if off + 4 > len(data):
        raise PEError("文件在偏移 %d 处被截断" % off)
    return struct.unpack_from("<I", data, off)[0]


def _u64(data, off):
    if off + 8 > len(data):
        raise PEError("文件在偏移 %d 处被截断" % off)
    return struct.unpack_from("<Q", data, off)[0]


class PEFile:
    def __init__(self, path):
        self.path = path
        with open(path, "rb") as f:
            self.data = f.read()
        data = self.data
        if len(data) < 0x40 or data[:2] != b"MZ":
            raise PEError("缺少 MZ 标志")
        pe_off = _u32(data, 0x3C)
        if pe_off + 24 > len(data) or data[pe_off:pe_off + 4] != b"PE\0\0":
            raise PEError("e_lfanew 指向的不是 PE\\0\\0")
        # IMAGE_FILE_HEADER
        self.num_sections = _u16(data, pe_off + 6)
        opt_size = _u16(data, pe_off + 20)
        opt = pe_off + 24
        if opt + opt_size > len(data):
            raise PEError("IMAGE_OPTIONAL_HEADER 被截断")
        magic = _u16(data, opt)
        if magic == 0x20B:
            pe32plus = True
        elif magic == 0x10B:
            pe32plus = False
        else:
            raise PEError("未知的 Optional Header magic 0x%x" % magic)
        # NumberOfRvaAndSizes 在 PE32 是 +92、PE32+ 是 +108；
        # DataDirectory 起始分别是 +96 / +112。
        self.num_dirs = _u32(data, opt + (108 if pe32plus else 92))
        dd = opt + (112 if pe32plus else 96)
        self.image_base = (_u64(data, opt + 24) if pe32plus
                           else _u32(data, opt + 28))
        self.dirs = []
        for i in range(min(self.num_dirs, 16)):
            o = dd + i * 8
            if o + 8 > len(data):
                break
            self.dirs.append((_u32(data, o), _u32(data, o + 4)))
        # Section headers：VirtualAddress / VirtualSize / SizeOfRawData /
        # PointerToRawData，用于 RVA -> 文件偏移。
        sec_base = opt + opt_size
        self.sections = []
        for i in range(self.num_sections):
            o = sec_base + i * 40
            if o + 40 > len(data):
                raise PEError("section table 被截断")
            vsize = _u32(data, o + 8)
            vaddr = _u32(data, o + 12)
            raw_size = _u32(data, o + 16)
            raw_ptr = _u32(data, o + 20)
            self.sections.append((vaddr, max(vsize, raw_size), raw_ptr))

    def directory(self, index):
        return self.dirs[index] if index < len(self.dirs) else (0, 0)

    def rva_to_offset(self, rva):
        if rva < 0:
            return None
        for vaddr, span, raw_ptr in self.sections:
            if vaddr <= rva < vaddr + span:
                off = raw_ptr + (rva - vaddr)
                return off if off < len(self.data) else None
        return None

    def cstring_at_rva(self, rva):
        off = self.rva_to_offset(rva)
        if off is None:
            return None
        end = self.data.find(b"\0", off)
        if end < 0:
            return None
        return self.data[off:end].decode("ascii", "replace")

    def imports(self):
        """返回 (普通导入 DLL 名列表, 延迟导入 DLL 名列表)。"""
        normal, delay = [], []
        # DataDirectory[1]：IMAGE_IMPORT_DESCRIPTOR，20 字节，+12 是 Name RVA。
        rva, _size = self.directory(1)
        if rva:
            off = self.rva_to_offset(rva)
            if off is None:
                raise PEError("导入表 RVA 0x%x 无法映射到文件偏移" % rva)
            for _ in range(4096):
                if off + 20 > len(self.data):
                    raise PEError("导入描述符表未正常终止")
                oft = _u32(self.data, off + 0)
                name_rva = _u32(self.data, off + 12)
                first_thunk = _u32(self.data, off + 16)
                if oft == 0 and name_rva == 0 and first_thunk == 0:
                    break  # 全零描述符 = 结束
                name = self.cstring_at_rva(name_rva)
                if name:
                    normal.append(name)
                off += 20
            else:
                raise PEError("导入描述符超过 4096 项")
        # DataDirectory[13]：IMAGE_DELAYLOAD_DESCRIPTOR，32 字节。
        # Attributes bit0 (dlattrRva) 为 1 时字段是 RVA，为 0 时是 VA
        # （需减 ImageBase）。
        rva, _size = self.directory(13)
        if rva:
            off = self.rva_to_offset(rva)
            if off is None:
                raise PEError("延迟导入表 RVA 0x%x 无法映射" % rva)
            for _ in range(4096):
                if off + 32 > len(self.data):
                    raise PEError("延迟导入描述符表未正常终止")
                attrs = _u32(self.data, off + 0)
                name_field = _u32(self.data, off + 4)
                iat = _u32(self.data, off + 12)
                intab = _u32(self.data, off + 16)
                if name_field == 0 and iat == 0 and intab == 0:
                    break
                if attrs & 1:
                    name_rva = name_field
                else:
                    name_rva = name_field - self.image_base
                name = self.cstring_at_rva(name_rva)
                if name is None and not (attrs & 1):
                    # 少数 PE32+ 链接器仍把 RVA 写在 VA 字段里，兜底再试一次。
                    name = self.cstring_at_rva(name_field)
                if name:
                    delay.append(name)
                off += 32
            else:
                raise PEError("延迟导入描述符超过 4096 项")
        return normal, delay

    # ---- 版本资源 ---------------------------------------------------------
    def version_info(self):
        """返回 (FileVersion, ProductVersion)；解析异常降级为 (None, None)。"""
        try:
            return self._version_info()
        except (PEError, struct.error, UnicodeError, IndexError, ValueError):
            return (None, None)

    def _version_info(self):
        rva, _size = self.directory(2)
        if not rva:
            return (None, None)
        self.rsrc_rva = rva
        root = self.rva_to_offset(rva)
        if root is None:
            return (None, None)
        blob = None
        # 三级资源目录：Type(16 = RT_VERSION) -> Name -> Language -> DataEntry
        for type_id, off in self._res_entries(root):
            if type_id != 16 or not (off & 0x80000000):
                continue
            lvl2 = self._res_rel(off & 0x7FFFFFFF)
            if lvl2 is None:
                continue
            for _name_id, off2 in self._res_entries(lvl2):
                if not (off2 & 0x80000000):
                    continue
                lvl3 = self._res_rel(off2 & 0x7FFFFFFF)
                if lvl3 is None:
                    continue
                for _lang_id, off3 in self._res_entries(lvl3):
                    if off3 & 0x80000000:
                        continue
                    de = self._res_rel(off3 & 0x7FFFFFFF)
                    if de is None or de + 16 > len(self.data):
                        continue
                    data_rva = _u32(self.data, de + 0)
                    size = _u32(self.data, de + 4)
                    o = self.rva_to_offset(data_rva)
                    if o is not None:
                        blob = self.data[o:o + size]
                        break
                if blob:
                    break
            if blob:
                break
        if not blob:
            return (None, None)
        return self._parse_versioninfo(blob)

    def _res_entries(self, abs_off):
        """解析 IMAGE_RESOURCE_DIRECTORY 条目，返回 (Id, OffsetToData)。"""
        if abs_off + 16 > len(self.data):
            return []
        named = _u16(self.data, abs_off + 12)
        ids = _u16(self.data, abs_off + 14)
        out = []
        for i in range(min(named + ids, 4096)):
            o = abs_off + 16 + i * 8
            if o + 8 > len(self.data):
                break
            out.append((_u32(self.data, o), _u32(self.data, o + 4)))
        return out

    def _res_rel(self, rel):
        """资源目录内相对偏移（相对 .rsrc 起始 RVA）-> 文件绝对偏移。"""
        return self.rva_to_offset(self.rsrc_rva + rel)

    @staticmethod
    def _parse_versioninfo(blob):
        """解析 VS_VERSIONINFO：StringFileInfo 的 FileVersion /
        ProductVersion 优先，回退 VS_FIXEDFILEINFO 的 dwFileVersionMS/LS。"""
        if len(blob) < 6:
            return (None, None)
        w_length = _u16(blob, 0)
        w_value_length = _u16(blob, 2)
        _w_type = _u16(blob, 4)
        # szKey：L"VS_VERSION_INFO"（UTF-16LE，双 \0 结尾），后按 4 字节对齐
        p = 6
        while p + 2 <= len(blob) and blob[p:p + 2] != b"\0\0":
            p += 2
        p += 2
        p = (p + 3) & ~3
        fixed_file = fixed_prod = None
        if w_value_length >= 52 and p + 52 <= len(blob):
            if _u32(blob, p) == 0xFEEF04BD:  # VS_FIXEDFILEINFO.dwSignature
                def fmt(ms, ls):
                    return "%d.%d.%d.%d" % (ms >> 16, ms & 0xFFFF,
                                            ls >> 16, ls & 0xFFFF)
                fixed_file = fmt(_u32(blob, p + 8), _u32(blob, p + 12))
                fixed_prod = fmt(_u32(blob, p + 16), _u32(blob, p + 20))
            p += w_value_length
            p = (p + 3) & ~3
        strings = {}
        PEFile._walk_children(blob, p, min(w_length, len(blob)), strings, 0)
        file_ver = strings.get("FileVersion") or fixed_file
        prod_ver = strings.get("ProductVersion") or fixed_prod
        return (file_ver, prod_ver)

    @staticmethod
    def _walk_children(blob, q, end, strings, depth):
        if depth > 4:
            return
        while q + 6 <= end:
            w_length = _u16(blob, q)
            w_value_length = _u16(blob, q + 2)
            w_type = _u16(blob, q + 4)
            if w_length < 6 or q + w_length > end:
                break
            node_end = q + w_length
            p = q + 6
            while p + 2 <= node_end and blob[p:p + 2] != b"\0\0":
                p += 2
            key = blob[q + 6:p].decode("utf-16-le", "replace")
            p += 2
            p = (p + 3) & ~3
            value_start = p
            if w_value_length == 0:
                # 容器节点（StringFileInfo / StringTable / VarFileInfo）：
                # 子节点紧跟在对齐后的 szKey 之后。
                PEFile._walk_children(blob, value_start, node_end,
                                      strings, depth + 1)
            elif w_type == 1 and w_value_length > 0:
                raw = blob[value_start:value_start + w_value_length * 2]
                strings[key] = raw.decode("utf-16-le", "replace").rstrip("\0")
            q += (w_length + 3) & ~3


def collect_files(dist):
    """os.walk 收集全部 PE 与 dist 内全部文件名（小写）。"""
    pes = []
    all_names = set()
    for dirpath, _dirnames, filenames in os.walk(dist):
        for fn in filenames:
            all_names.add(fn.lower())
            if fn.lower().endswith((".exe", ".dll")):
                pes.append(os.path.join(dirpath, fn))
    pes.sort()
    return pes, all_names


def files_in_dir(path):
    """目录内（仅顶层）文件名小写集合。"""
    if not os.path.isdir(path):
        return set()
    try:
        return set(fn.lower() for fn in os.listdir(path)
                   if os.path.isfile(os.path.join(path, fn)))
    except OSError:
        return set()


def base_dir_for(pe_path, dist, player_root):
    """导入者自己的 DLL 搜索起点：player/ 子树用 player/，其余用 dist/。"""
    try:
        rel = os.path.relpath(pe_path, player_root)
        if rel == "." or not rel.startswith(".."):
            return player_root
    except ValueError:
        pass
    return dist


def main(argv=None):
    ap = argparse.ArgumentParser(
        description="审计 dist/ 下所有 PE 的导入表与版本资源")
    ap.add_argument("dist", help="发行目录（如 dist）")
    ap.add_argument("--expect-qt", dest="expect_qt", default=None,
                    help="Qt6Core.dll / Qt6Quick.dll 的 FileVersion 前缀，如 6.11")
    ap.add_argument("--expect-openssl", dest="expect_openssl", default=None,
                    help="libcrypto/libssl 的 FileVersion 前缀，如 3.5")
    ap.add_argument("-v", "--verbose", action="store_true",
                    help="逐 PE 打印导入统计（默认只打印摘要与失败项）")
    args = ap.parse_args(argv)
    dist = os.path.abspath(args.dist)
    if not os.path.isdir(dist):
        print("PE_PARSE_ERROR dist 目录不存在: %s" % dist)
        sys.exit(1)
    player_root = os.path.join(dist, "player")
    pes, dist_names = collect_files(dist)
    if not pes:
        print("PE_PARSE_ERROR 在 %s 下没有找到任何 *.exe / *.dll" % dist)
        sys.exit(1)
    base_files = {
        dist: files_in_dir(dist),
        player_root: files_in_dir(player_root),
    }
    print("PE_AUDIT 扫描 %d 个 PE: %s" % (len(pes), dist))
    failures = []
    total_normal = total_delay = 0
    for pe_path in pes:
        rel = os.path.relpath(pe_path, dist).replace("\\", "/")
        try:
            pe = PEFile(pe_path)
            normal, delay = pe.imports()
        except (PEError, struct.error, OSError) as ex:
            print("PE_PARSE_ERROR %s: %s" % (rel, ex))
            failures.append(("PE_PARSE_ERROR", "%s: %s" % (rel, ex)))
            continue
        total_normal += len(normal)
        total_delay += len(delay)
        if args.verbose:
            print("PE  %-62s normal=%-3d delay=%-3d"
                  % (rel, len(normal), len(delay)))
        base = base_dir_for(pe_path, dist, player_root)
        base_rel = os.path.relpath(base, dist).replace("\\", "/") or "."
        for kind, names in (("普通", normal), ("延迟", delay)):
            for name in names:
                low = name.lower()
                if is_system_dll(low):
                    continue
                if is_runtime_dll(low):
                    # 运行时 DLL 必须出现在导入者自己的搜索目录里，
                    # 不能只靠「dist 里别处有一份」蒙混过关（两处目录
                    # 各自独立，dist/player/ 不会回退到 dist/）。
                    if low not in base_files.get(base, set()):
                        msg = ("MISSING_RUNTIME_DLL %s imported by %s "
                               "(%s导入，应在 %s/ 下随包)"
                               % (name, rel, kind, base_rel))
                        print(msg)
                        failures.append(("MISSING_RUNTIME_DLL", msg))
                    continue
                if low in dist_names:
                    continue
                msg = ("MISSING_RUNTIME_DLL %s imported by %s "
                       "(%s导入，dist 内无同名文件)" % (name, rel, kind))
                print(msg)
                failures.append(("MISSING_RUNTIME_DLL", msg))
    # 版本资源断言
    if args.expect_qt or args.expect_openssl:
        checks = []
        if args.expect_qt:
            for fn in ("Qt6Core.dll", "Qt6Quick.dll"):
                checks.append((os.path.join(player_root, fn),
                               args.expect_qt, "Qt"))
        if args.expect_openssl:
            for fn in ("libcrypto-3-x64.dll", "libssl-3-x64.dll"):
                checks.append((os.path.join(player_root, fn),
                               args.expect_openssl, "OpenSSL"))
        print("-" * 72)
        for path, expect, label in checks:
            rel = os.path.relpath(path, dist).replace("\\", "/")
            if not os.path.isfile(path):
                msg = ("VERSION_MISMATCH %s: 文件不存在（期望 %s %s*）"
                       % (rel, label, expect))
                print(msg)
                failures.append(("VERSION_MISMATCH", msg))
                continue
            try:
                file_ver, prod_ver = PEFile(path).version_info()
            except (PEError, struct.error, OSError) as ex:
                msg = "VERSION_MISMATCH %s: 版本资源解析失败 %s" % (rel, ex)
                print(msg)
                failures.append(("VERSION_MISMATCH", msg))
                continue
            ver = file_ver or prod_ver
            if not ver:
                msg = ("VERSION_MISMATCH %s: 读不到 FileVersion/ProductVersion"
                       "（期望 %s %s*）" % (rel, label, expect))
                print(msg)
                failures.append(("VERSION_MISMATCH", msg))
            elif not ver.startswith(expect):
                msg = ("VERSION_MISMATCH %s: FileVersion=%s 与期望前缀 %s 不符"
                       % (rel, ver, expect))
                print(msg)
                failures.append(("VERSION_MISMATCH", msg))
            else:
                print("VERSION %-34s FileVersion=%-14s OK (%s %s*)"
                      % (rel, ver, label, expect))
    print("-" * 72)
    print("导入统计：%d 个 PE，普通导入 %d 项，延迟导入 %d 项"
          % (len(pes), total_normal, total_delay))
    if failures:
        print("PE_AUDIT_FAILED — 共 %d 项问题：" % len(failures))
        for kind, detail in failures:
            print("  [%s] %s" % (kind, detail))
        sys.exit(1)
    print("PE_AUDIT_OK")
    sys.exit(0)


if __name__ == "__main__":
    main()

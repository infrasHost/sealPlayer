"""在把 Lua reporter 换成 C++ 编码器 *之前*，录制 7 类原始 mpv 事件的逐字节 golden。

用途
----
sealPlayer 的 Qt/libmpv 播放器通过注入 ``player/scripts/reporter.lua`` 向 stdout
逐行输出 7 类原始事件（``start-file`` / ``file-loaded`` / ``seek`` / ``end-file`` /
``time-pos`` / ``pause`` / ``speed``），每行形如 ``HILLS_MPV_EVENT:<紧凑JSON>\\n``。
改造为 C++ 编码器后，单元测试需要一份「改造前 Lua 真实输出」的 golden 做逐字节比对。
本脚本在改造前运行一次，生成 ``app/tool/parity/unit_baseline.json``。

为什么用 ctypes
---------------
本机只有 ``dist/player/libmpv-2.dll``（mpv v0.41 shinchiro 构建），既没有 mpv.exe
也没有 ffmpeg，无法用命令行录。好在 libmpv 导出了 C API，Python 标准库 ``ctypes``
可以直接加载 DLL：创建句柄 -> 设 ``vo/ao=null`` -> ``mpv_initialize`` ->
``load-script`` 注入 reporter.lua -> ``loadfile`` 加载短片 -> 发命令触发 7 类事件
-> ``quit``。注意 ``mpv_create.restype`` 必须设成 ``ctypes.c_void_p``：64 位进程里
默认 ``c_int`` 会把句柄截断成 32 位，传回 DLL 直接崩（本项目踩过的坑）。

为什么要重定向 fd 1
------------------
Lua 的 ``io.stdout:write`` 与 Python 自身的 stdout 共用操作系统 fd 1（本机 DLL 与
Python 3.13 都链接 UCRT，共享同一个 ``stdout`` FILE*），两边会互相混写、且 Python
的 print 会污染待录数据。做法：驱动前用 ``os.dup`` 备份 fd 1，``os.dup2`` 把 fd 1
临时指向一个临时文件；驱动期间**绝不向 stdout 写任何东西**（进度一律走
``sys.stderr``），只靠 Lua 自己的 ``io.stdout:flush()`` 落盘；驱动结束后恢复 fd 1，
再从临时文件里只挑出以 ``HILLS_MPV_EVENT:`` 开头的行。

一次性历史录制器（当前仓库已退役 Lua）
--------------------------------------
Lua reporter 现已被 C++ ``ShellReporter`` 取代，仓库里不再有
``player/scripts/reporter.lua``，因此**默认参数已无法直接运行**。golden 已在改造前
一次性录好并纳入版本控制，C++ 契约测试加载这份 JSON 与自身编码结果逐字段比对。
脚本保留下来是为了给基线留一份可复现的出处；若确实需要重放，先从 git 历史取出
旧脚本，再用 ``--script`` 显式指定路径：

    git show e678c87:player/scripts/reporter.lua > /tmp/retired_reporter.lua
    python tool/record_lua_baseline.py --script /tmp/retired_reporter.lua

本脚本只依赖标准库。录制完成请同时核对 ``app/tool/parity/unit_baseline.json``
的 ``assertions`` 全为 true，且契约测试仍通过。

用法（仓库根运行）::

    python tool/record_lua_baseline.py --script <retired reporter.lua>
    python tool/record_lua_baseline.py --dll <...> --script <...> --media <...> --out <...>
"""

from __future__ import annotations

import argparse
import ctypes
import json
import os
import re
import sys
import tempfile
import time
import traceback
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
PREFIX = "HILLS_MPV_EVENT:"
KINDS = (
    "start-file",
    "file-loaded",
    "seek",
    "end-file",
    "time-pos",
    "pause",
    "speed",
)
NUMERIC_KEYS = frozenset({"time_pos", "speed"})
INT_KEYS = frozenset({"playlist_pos", "playlist_entry_id"})
FORCED_STR_KEYS = frozenset({"media_title", "path"})
PLACEHOLDER = "<str>"


def log(msg: str) -> None:
    """进度信息只写 stderr —— 驱动期间 fd 1 被重定向，绝不能碰 stdout。"""
    sys.stderr.write(msg + "\n")
    sys.stderr.flush()


def mpv_quote(path: Path) -> str:
    """绝对路径转正斜杠并用 mpv 命令引号包起来（含空格/引号也安全）。"""
    s = path.as_posix()
    return '"' + s.replace('"', '\\"') + '"'


def needs_scrub(s: str, repo_root: str) -> bool:
    """字符串里是否含本机绝对路径或端口（URL / host:port）。"""
    if repo_root and (repo_root in s or repo_root.replace("\\", "/") in s):
        return True
    if re.match(r"^[A-Za-z]:[\\/]", s):                        # D:/ 或 D:\ 本地绝对路径
        return True
    if s.startswith("\\\\"):                                    # UNC 路径
        return True
    if "://" in s:                                              # 含 scheme 的 URL（含 host:port）
        return True
    if re.search(r"\b\d{1,3}(?:\.\d{1,3}){3}:\d{2,5}\b", s):  # IPv4:port
        return True
    if re.search(r"\blocalhost:\d{2,5}\b", s):                 # localhost:port
        return True
    return False


def scrub(value, repo_root: str):
    s = str(value)
    return PLACEHOLDER if needs_scrub(s, repo_root) else s


def normalize(obj: dict, repo_root: str) -> dict:
    """按固定占位符替换易变字段，得到稳定可比对的对象。"""
    out = {}
    for k, v in obj.items():
        if k in NUMERIC_KEYS:
            out[k] = 1.0
        elif k in INT_KEYS:
            out[k] = 1
        elif k in FORCED_STR_KEYS:
            out[k] = PLACEHOLDER
        elif isinstance(v, str):
            out[k] = scrub(v, repo_root)
        else:
            out[k] = v
    return out


def dump_norm(norm: dict) -> str:
    """固定 key 顺序：event 第一，其余 sorted();紧凑 JSON;拼成 wire 行。"""
    ordered = {}
    if "event" in norm:
        ordered["event"] = norm["event"]
    for k in sorted(norm):
        if k != "event":
            ordered[k] = norm[k]
    body = json.dumps(ordered, separators=(",", ":"), ensure_ascii=False)
    return PREFIX + body + "\n"


class Mpv:
    def __init__(self, dll: Path):
        # 返回值句柄要保持存活，否则目录会从 DLL 搜索路径里被移除。
        self._dll_dir = (
            os.add_dll_directory(str(dll.parent))
            if hasattr(os, "add_dll_directory")
            else None
        )
        self.lib = ctypes.CDLL(str(dll))
        lib = self.lib
        # 关键：句柄是 64 位指针，必须用 c_void_p，否则被截断成 c_int 会崩。
        lib.mpv_create.argtypes = []
        lib.mpv_create.restype = ctypes.c_void_p
        lib.mpv_initialize.argtypes = [ctypes.c_void_p]
        lib.mpv_initialize.restype = ctypes.c_int
        lib.mpv_set_option_string.argtypes = [
            ctypes.c_void_p, ctypes.c_char_p, ctypes.c_char_p
        ]
        lib.mpv_set_option_string.restype = ctypes.c_int
        lib.mpv_command_string.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
        lib.mpv_command_string.restype = ctypes.c_int
        lib.mpv_terminate_destroy.argtypes = [ctypes.c_void_p]
        lib.mpv_terminate_destroy.restype = None
        lib.mpv_wait_event.argtypes = [ctypes.c_void_p, ctypes.c_double]
        lib.mpv_wait_event.restype = ctypes.c_void_p
        # 本构建没有 mpv_get_property_number；读数值属性走 mpv_get_property +
        # MPV_FORMAT_DOUBLE(=5)，仅用于诊断日志，非必需路径。
        lib.mpv_get_property.argtypes = [
            ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int, ctypes.c_void_p
        ]
        lib.mpv_get_property.restype = ctypes.c_int
        self.ctx = None


def drive(mpv: Mpv, script: Path, media: Path) -> None:
    lib = mpv.lib
    ctx = lib.mpv_create()
    if not ctx:
        raise RuntimeError("mpv_create() returned NULL")
    mpv.ctx = ctx

    for opt, val in ((b"vo", b"null"), (b"ao", b"null"),
                     (b"idle", b"yes"), (b"terminal", b"no")):
        rc = lib.mpv_set_option_string(ctx, opt, val)
        if rc < 0:
            log(f"WARN mpv_set_option_string({opt!r}) rc={rc}")
    rc = lib.mpv_initialize(ctx)
    if rc < 0:
        raise RuntimeError(f"mpv_initialize() failed rc={rc}")
    log("mpv_initialize ok")

    def command(s: str) -> None:
        rc = lib.mpv_command_string(ctx, s.encode("utf-8"))
        if rc < 0:
            log(f"WARN command {s!r} rc={rc}")

    def pump(seconds: float) -> None:
        # 既等待 wall-clock 时间让 mpv 核心线程有机会跑 Lua 回调，又用 wait_event
        # 排空客户端事件队列，避免队列堆积把 core 阻塞（替代裸 time.sleep）。
        end = time.monotonic() + seconds
        while time.monotonic() < end:
            lib.mpv_wait_event(ctx, 0.02)

    command(f"load-script {mpv_quote(script)}")
    pump(0.25)
    command(f"loadfile {mpv_quote(media)}")
    pump(0.45)
    command("set pause yes")
    pump(0.25)
    command("seek 2 absolute")
    pump(0.25)
    command("set speed 1.5")
    pump(0.25)
    command("set pause no")
    pump(0.25)
    pump(0.8)  # 让 time-pos 观察回调至少出现几行

    cur = ctypes.c_double(0.0)
    prc = lib.mpv_get_property(ctx, b"time-pos", 5, ctypes.byref(cur))  # MPV_FORMAT_DOUBLE
    log(f"diagnostic time-pos={cur.value} rc={prc}")

    command("quit")
    pump(0.5)  # 给 quit 触发的 end-file 回调留出执行时间
    log("drive sequence finished")


def record(dll: Path, script: Path, media: Path) -> str:
    """把 fd 1 临时重定向到临时文件，驱动 mpv，返回捕获到的 stdout 文本。"""
    sys.stdout.flush()
    sys.stderr.flush()
    saved = os.dup(1)
    tmp = tempfile.TemporaryFile(mode="w+b")
    mpv = None
    try:
        os.dup2(tmp.fileno(), 1)
        log("fd 1 -> temp file; driving libmpv (progress only on stderr)")
        mpv = Mpv(dll)
        drive(mpv, script, media)
    finally:
        # 先销毁 mpv（期间可能还有尾部 Lua 输出，仍写进临时文件），再恢复 fd 1。
        if mpv is not None and mpv.ctx:
            try:
                mpv.lib.mpv_terminate_destroy(mpv.ctx)
                mpv.ctx = None
            except Exception:
                traceback.print_exc(file=sys.stderr)
        os.dup2(saved, 1)
        os.close(saved)
        # 用 os.lseek/os.read 直接读，绕开 Python 缓冲，避开共享 fd 偏移的坑。
        os.lseek(tmp.fileno(), 0, os.SEEK_SET)
        chunks = []
        while True:
            chunk = os.read(tmp.fileno(), 1 << 16)
            if not chunk:
                break
            chunks.append(chunk)
        tmp.close()
    return b"".join(chunks).decode("utf-8", "replace")


def resolve(p: str) -> Path:
    q = Path(p)
    return q if q.is_absolute() else (REPO_ROOT / q)


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="record reporter.lua golden baseline")
    ap.add_argument("--dll", default="dist/player/libmpv-2.dll")
    ap.add_argument("--script", default="player/scripts/reporter.lua")
    ap.add_argument("--media", default=".claude/tmp/clip4s.mp4")
    ap.add_argument("--out", default="app/tool/parity/unit_baseline.json")
    args = ap.parse_args(argv)

    dll = resolve(args.dll)
    script = resolve(args.script)
    media = resolve(args.media)
    out = resolve(args.out)

    for label, p in (("dll", dll), ("script", script), ("media", media)):
        if not p.exists():
            log(f"ERROR missing {label}: {p.as_posix()}")
            if label == "script":
                log("The Lua reporter was retired in favour of the C++ "
                    "ShellReporter. To replay the baseline, restore the old "
                    "script from git history and pass --script explicitly: "
                    "git show e678c87:player/scripts/reporter.lua > /tmp/"
                    "retired_reporter.lua")
            return 1
    log(f"dll    = {dll.as_posix()}")
    log(f"script = {script.as_posix()}")
    log(f"media  = {media.as_posix()}")
    log(f"out    = {out.as_posix()}")
    out.parent.mkdir(parents=True, exist_ok=True)

    try:
        raw = record(dll, script, media)
    except BaseException:
        log("ERROR failed to drive libmpv / capture stdout:")
        traceback.print_exc(file=sys.stderr)
        return 1

    lines = [ln for ln in raw.splitlines() if ln.startswith(PREFIX)]
    log(f"captured {len(lines)} HILLS_MPV_EVENT line(s) "
        f"(raw stdout {len(raw)} bytes)")

    by_kind = {}
    for ln in lines:
        try:
            obj = json.loads(ln[len(PREFIX):])
        except json.JSONDecodeError:
            log("WARN skip malformed event line")
            continue
        if isinstance(obj, dict) and obj.get("event") in KINDS:
            by_kind.setdefault(obj["event"], []).append(obj)
    for k in KINDS:
        log(f"  {k:12s} {len(by_kind.get(k, []))} sample(s)")

    start_objs = by_kind.get("start-file", [])
    end_objs = by_kind.get("end-file", [])
    assertions = {
        "start_file_has_no_reason": bool(start_objs)
        and all("reason" not in o for o in start_objs),
        "reason_is_string": bool(end_objs)
        and all(isinstance(o.get("reason"), str) for o in end_objs),
        "error_is_string_when_present": all(
            isinstance(o["error"], str) for o in end_objs if "error" in o
        ),
        "all_seven_kinds_captured": all(bool(by_kind.get(k)) for k in KINDS),
    }

    missing = [k for k in KINDS if not by_kind.get(k)]
    failed = [k for k, v in assertions.items() if not v]
    if missing or failed:
        if missing:
            log("ERROR missing event kinds: " + ", ".join(missing))
        if failed:
            log("ERROR false assertions: " + ", ".join(failed))
        log("ERROR refusing to write incomplete baseline (exit 1)")
        return 1

    repo_root = str(REPO_ROOT)
    events = {}
    norms = {}
    for k in KINDS:
        norm = normalize(by_kind[k][0], repo_root)
        norms[k] = norm
        events[k] = dump_norm(norm)

    # 派生条目：覆盖可选字段 error（字符串），以及 start-file 无 reason 的断言标记。
    ef = dict(norms["end-file"])
    ef["error"] = "loading failed"
    events["end-file-with-error"] = dump_norm(ef)
    events["start-file-no-reason"] = assertions["start_file_has_no_reason"]

    baseline = {
        "version": 1,
        "source": "player/scripts/reporter.lua via libmpv ctypes",
        "events": events,
        "assertions": assertions,
    }
    text = json.dumps(baseline, ensure_ascii=False, indent=2) + "\n"

    # 原子写：先写同目录临时文件再 replace，保证输出文件永远是完整的。
    tmp_out = out.with_name(out.name + ".tmp")
    tmp_out.write_bytes(text.encode("utf-8"))
    os.replace(tmp_out, out)

    n = sum(1 for k in KINDS if by_kind.get(k))
    log(f"LUA_BASELINE_OK kinds={n} out={out.as_posix()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

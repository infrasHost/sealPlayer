// Windows .NET Framework 4.8. Generate ephemeral test identities; never open a certificate store.
using System;
using System.IO;
using System.Net;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text;

class GuestFixtureCerts {
    static void Pem(string dir, string name, string type, byte[] der) {
        using (var stream = new FileStream(Path.Combine(dir, name), FileMode.CreateNew, FileAccess.Write))
        using (var writer = new StreamWriter(stream, Encoding.ASCII)) {
            writer.WriteLine("-----BEGIN " + type + "-----");
            writer.WriteLine(Convert.ToBase64String(der, Base64FormattingOptions.InsertLineBreaks));
            writer.WriteLine("-----END " + type + "-----");
        }
    }
    static int Main(string[] args) {
        bool business = args.Length == 2 && args[1] == "business-fixture";
        if ((!business && args.Length != 1) || !Directory.Exists(args[0])) return 1;
        foreach (var label in new [] {"good", "bad"}) {
            using (var issuer = new RSACng(2048))
            using (var key = new RSACng(2048)) {
                var start = DateTimeOffset.UtcNow.AddHours(-2);
                var sha = HashAlgorithmName.SHA256;
                var pad = RSASignaturePadding.Pkcs1;
                var issuerReq = new CertificateRequest("CN=Fixture-" + label + "-CA", issuer, sha, pad);
                issuerReq.CertificateExtensions.Add(new X509BasicConstraintsExtension(true, false, 0, true));
                using (var ca = issuerReq.CreateSelfSigned(start, start.AddDays(2))) {
                    var leafReq = new CertificateRequest("CN=127.0.0.1", key, sha, pad);
                    var san = new SubjectAlternativeNameBuilder();
                    san.AddIpAddress(IPAddress.Loopback);
                    if (business) san.AddIpAddress(IPAddress.Parse("192.0.2.81"));
                    leafReq.CertificateExtensions.Add(san.Build());
                    leafReq.CertificateExtensions.Add(new X509BasicConstraintsExtension(false, false, 0, true));
                    using (var leaf = leafReq.Create(ca, start, start.AddDays(1), Guid.NewGuid().ToByteArray())) {
                        Pem(args[0], label + ".crt", "CERTIFICATE", leaf.RawData);
                        Pem(args[0], label + ".key", "PRIVATE KEY", key.Key.Export(CngKeyBlobFormat.Pkcs8PrivateBlob));
                        Pem(args[0], label == "good" ? "trusted-ca.pem" : "other-ca.pem", "CERTIFICATE", ca.RawData);
                    }
                }
            }
        }
        return 0;
    }
}

# Certificate pinning for links of the Xray kind (`pcs=` / `pinnedPeerCertSha256`): Xray pins the SHA-256 of a whole
# certificate (the leaf or a CA in its verified chain), stock sing-box 1.14 only the SHA-256 of the leaf's public key
# (`certificate_public_key_sha256`). Because `InsecureSkipVerify` is true when pinning is used, any certificate beyond
# `rawCerts[0]` is accepted only if it is a CA and every link from `rawCerts[0]` up to it has a valid X.509 signature.
import io


def read(p):
    return io.open(p, encoding="utf8").read()


def write(p, s):
    io.open(p, "w", encoding="utf8", newline="\n").write(s)


def rep(s, a, b):
    assert a in s, a[:80]
    return s.replace(a, b, 1)


p = "patched/sing-box/common/tls/std_client.go"
s = read(p)
s = rep(
    s,
    "\thashValue := sha256.Sum256(pubKeyBytes)\n\tfor _, value := range knownHashValues {\n\t\tif bytes.Equal(value, hashValue[:]) {\n\t\t\treturn nil\n\t\t}\n\t}\n",
    "\thashValue := sha256.Sum256(pubKeyBytes)\n\tfor _, value := range knownHashValues {\n\t\tif bytes.Equal(value, hashValue[:]) {\n\t\t\treturn nil\n\t\t}\n\t}\n"
    "\tleafHash := sha256.Sum256(rawCerts[0])\n\tfor _, value := range knownHashValues {\n\t\tif bytes.Equal(value, leafHash[:]) {\n\t\t\treturn nil\n\t\t}\n\t}\n"
    "\tprevCert := leafCertificate\n"
    "\tfor i := 1; i < len(rawCerts); i++ {\n"
    "\t\tissuerCert, parseErr := x509.ParseCertificate(rawCerts[i])\n"
    "\t\tif parseErr != nil || !issuerCert.IsCA || prevCert.CheckSignatureFrom(issuerCert) != nil {\n"
    "\t\t\tbreak\n"
    "\t\t}\n"
    "\t\tprevCert = issuerCert\n"
    "\t\tcertHash := sha256.Sum256(rawCerts[i])\n"
    "\t\tfor _, value := range knownHashValues {\n"
    "\t\t\tif bytes.Equal(value, certHash[:]) {\n"
    "\t\t\t\treturn nil\n"
    "\t\t\t}\n"
    "\t\t}\n"
    "\t}\n",
)
write(p, s)
print("pin patched")

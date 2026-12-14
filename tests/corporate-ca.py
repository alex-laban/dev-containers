"""Exercise installed CA handling on loopback only, inside a disposable container."""

import base64
import functools
import hashlib
import http.server
import os
from pathlib import Path
import shutil
import ssl
import subprocess
import sys
import tempfile
import threading
import urllib.error
import urllib.request
import zipfile


def run(*args, **kwargs):
    return subprocess.run(args, check=True, **kwargs)


def client(mode, url, directory):
    import requests

    directory = Path(directory)
    env = {**os.environ, "UV_HTTP_RETRIES": "0", "UV_HTTP_TIMEOUT": "5",
           "UV_CACHE_DIR": str(directory / "uv-cache")}
    venv = directory / "venv"
    if not venv.exists():
        run("uv", "venv", "--offline", "--python", "/opt/python/bin/python3", str(venv), env=env)
    install = ["uv", "pip", "install", "--no-config", "--no-cache", "--python", str(venv / "bin/python"),
               "--default-index", url + "/simple", "--require-hashes", "-r", str(directory / "fixture.lock")]
    if mode == "untrusted":
        try:
            requests.get(url, timeout=5)
        except requests.exceptions.SSLError:
            pass
        else:
            raise AssertionError("Requests accepted an untrusted CA")
        result = subprocess.run(install, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        assert result.returncode != 0 and "certificate" in result.stdout.lower(), result.stdout
        print("Untrusted CA rejected by Requests and uv.")
        return

    run("curl", "--fail", "--silent", "--show-error", url, stdout=subprocess.DEVNULL)
    with urllib.request.urlopen(url, timeout=5) as response:
        assert response.status == 200
    assert requests.get(url, timeout=5).status_code == 200
    run(sys.executable, "-m", "pip", "--isolated", "--disable-pip-version-check", "download", "--no-cache-dir", "--retries", "0",
        "--timeout", "5", "--index-url", url + "/simple", "--require-hashes", "--only-binary", ":all:",
        "--dest", str(directory / "pip-download"), "-r", str(directory / "fixture.lock"))
    run(*install, env=env)
    run(str(venv / "bin/python"), "-c", "import ca_fixture; assert ca_fixture.value == 42")
    try:
        requests.get(url.replace("localhost", "127.0.0.1"), timeout=5)
    except requests.exceptions.SSLError:
        pass
    else:
        raise AssertionError("TLS hostname verification was disabled")
    print("System CA accepted by curl, CPython ssl, Requests, pip and uv; hostname checks remain enabled.")


def main():
    assert os.geteuid() == 0, "Run this fixture as root in a disposable container"
    assert os.environ.get("UV_SYSTEM_CERTS") == "1"
    assert os.environ.get("REQUESTS_CA_BUNDLE") == "/etc/pki/tls/certs/ca-bundle.crt"
    owner = Path(os.environ["HOME"]).stat()
    assert owner.st_uid != 0
    with tempfile.TemporaryDirectory() as temporary:
        root = Path(temporary)
        root.chmod(0o711)
        certificates, web, workspace = (root / name for name in ("certificates", "web", "client"))
        for directory in (certificates, web, workspace):
            directory.mkdir()
        os.chown(workspace, owner.st_uid, owner.st_gid)
        ca, key = certificates / "ca.crt", certificates / "ca.key"
        server_cert, server_key = certificates / "server.crt", certificates / "server.key"
        run("openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1",
            "-keyout", str(key), "-out", str(ca), "-subj", "/CN=Dev image test CA",
            "-addext", "basicConstraints=critical,CA:TRUE",
            "-addext", "keyUsage=critical,keyCertSign,cRLSign",
            "-addext", "subjectKeyIdentifier=hash", stderr=subprocess.DEVNULL)
        run("openssl", "req", "-new", "-newkey", "rsa:2048", "-nodes", "-keyout", str(server_key),
            "-out", str(certificates / "server.csr"), "-subj", "/CN=localhost", stderr=subprocess.DEVNULL)
        extensions = certificates / "extensions.cnf"
        extensions.write_text("subjectAltName=DNS:localhost\nextendedKeyUsage=serverAuth\n"
                              "basicConstraints=critical,CA:FALSE\n"
                              "keyUsage=critical,digitalSignature,keyEncipherment\n"
                              "subjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid,issuer\n")
        run("openssl", "x509", "-req", "-in", str(certificates / "server.csr"), "-CA", str(ca),
            "-CAkey", str(key), "-CAcreateserial", "-days", "1", "-out", str(server_cert),
            "-extfile", str(extensions), stderr=subprocess.DEVNULL)

        packages = web / "packages"
        packages.mkdir()
        wheel = packages / "ca_fixture-1.0.0-py3-none-any.whl"
        metadata = "ca_fixture-1.0.0.dist-info/"
        files = {
            "ca_fixture.py": "value = 42\n",
            metadata + "METADATA": "Metadata-Version: 2.1\nName: ca-fixture\nVersion: 1.0.0\n",
            metadata + "WHEEL": "Wheel-Version: 1.0\nGenerator: test\nRoot-Is-Purelib: true\nTag: py3-none-any\n",
        }
        records = []
        with zipfile.ZipFile(wheel, "w") as archive:
            for name, content in files.items():
                data = content.encode()
                archive.writestr(name, data)
                digest = base64.urlsafe_b64encode(hashlib.sha256(data).digest()).rstrip(b'=').decode()
                records.append(f"{name},sha256={digest},{len(data)}\n")
            archive.writestr(metadata + "RECORD", ''.join(records) + metadata + "RECORD,,\n")
        checksum = hashlib.sha256(wheel.read_bytes()).hexdigest()
        simple = web / "simple" / "ca-fixture"
        simple.mkdir(parents=True)
        (simple / "index.html").write_text(f'<a href="/packages/{wheel.name}#sha256={checksum}">wheel</a>')
        (workspace / "fixture.lock").write_text(f"ca-fixture==1.0.0 --hash=sha256:{checksum}\n")
        handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=str(web))
        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(server_cert, server_key)
        server.socket = context.wrap_socket(server.socket, server_side=True)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        url = f"https://localhost:{server.server_port}"
        command = [sys.executable, __file__, "client"]
        options = dict(user=owner.st_uid, group=owner.st_gid, extra_groups=[], cwd=workspace)
        try:
            run(*command, "untrusted", url, str(workspace), **options)
            # The same anchor location and update command used by base.sh.
            shutil.copyfile(ca, "/etc/pki/ca-trust/source/anchors/dev-image-test.crt")
            run("update-ca-trust")
            run(*command, "trusted", url, str(workspace), **options)
        finally:
            server.shutdown()
            server.server_close()


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "client":
        client(*sys.argv[2:])
    else:
        main()

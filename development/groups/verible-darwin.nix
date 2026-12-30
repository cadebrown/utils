{ pkgs }:
let
  version = "0.0.4318";
  tag = "v0.0-4318-g18044dc8";
in
assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
pkgs.stdenvNoCC.mkDerivation {
  pname = "verible";
  inherit version;
  src = pkgs.fetchurl {
    url = "https://github.com/chipsalliance/verible/releases/download/${tag}/verible-${tag}-macOS.tar.gz";
    hash = "sha256-nIX+qmMN8aKwXiYhM+7vhbthlUqUcNy9UON0cIYAey8=";
  };
  nativeBuildInputs = [ pkgs.python3 ];
  dontBuild = true;
  doCheck = true;
  checkPhase = ''
    runHook preCheck
    python3 - <<'PY'
import json
import os
import select
import subprocess
import time

bin_dir = os.path.abspath('bin')
names = ['verible-patch-tool', 'verible-verilog-diff', 'verible-verilog-format',
         'verible-verilog-kythe-extractor', 'verible-verilog-kythe-kzip-writer',
         'verible-verilog-lint', 'verible-verilog-ls', 'verible-verilog-obfuscate',
         'verible-verilog-preprocessor', 'verible-verilog-project', 'verible-verilog-syntax']
for name in names:
    p = subprocess.run([os.path.join(bin_dir, name), '--version'], capture_output=True, text=True)
    assert p.returncode == 0 and '${tag}' in p.stdout, (name, p.returncode, p.stdout, p.stderr)

def run(name, args, data):
    return subprocess.run([os.path.join(bin_dir, name), *args], input=data, capture_output=True, text=True)

good = 'module sample;\nendmodule\n'
bad = 'module sample( ;\n'
assert run('verible-verilog-syntax', ['-'], good).returncode == 0
assert run('verible-verilog-syntax', ['-'], bad).returncode != 0
unformatted = 'module sample;wire x;endmodule\n'
formatted = run('verible-verilog-format', ['-'], unformatted)
assert formatted.returncode == 0 and formatted.stdout != unformatted
assert run('verible-verilog-format', ['--verify', '-'], unformatted).returncode != 0
assert run('verible-verilog-format', ['--verify', '-'], formatted.stdout).returncode == 0
args = ['--ruleset=none', '--rules=+line-length', '-']
assert run('verible-verilog-lint', args, good).returncode == 0
assert run('verible-verilog-lint', args, 'module sample; // ' + 'x' * 120 + '\nendmodule\n').returncode != 0

proc = subprocess.Popen([os.path.join(bin_dir, 'verible-verilog-ls')], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
def send(msg):
    data = json.dumps(msg, separators=(',', ':')).encode()
    proc.stdin.write(b'Content-Length: ' + str(len(data)).encode() + b'\r\n\r\n' + data)
    proc.stdin.flush()
def receive():
    deadline = time.monotonic() + 20
    def read_one():
        left = deadline - time.monotonic()
        if left <= 0 or not select.select([proc.stdout], [], [], left)[0]:
            raise TimeoutError('LSP response timed out')
        b = os.read(proc.stdout.fileno(), 1)
        if not b:
            raise RuntimeError('LSP closed its output')
        return b
    header = b""
    while not header.endswith(b'\r\n\r\n'):
        header += read_one()
        if len(header) > 8192:
            raise ValueError('LSP response headers too large')
    length = int(next(line.split(b':', 1)[1] for line in header.split(b'\r\n') if line.lower().startswith(b'content-length:')))
    return json.loads(b"".join(read_one() for _ in range(length)))
try:
    send({'jsonrpc':'2.0', 'id':1, 'method':'initialize', 'params':{'processId':None, 'rootUri':None, 'capabilities':{}}})
    response = receive()
    assert response.get('id') == 1 and 'capabilities' in response.get('result', {}), response
    send({'jsonrpc':'2.0', 'method':'initialized', 'params':{}})
    send({'jsonrpc':'2.0', 'id':2, 'method':'unknown/method', 'params':{}})
    response = receive()
    assert response.get('id') == 2 and response.get('error', {}).get('code') == -32601, response
    send({'jsonrpc':'2.0', 'id':3, 'method':'shutdown', 'params':None})
    response = receive()
    assert response.get('id') == 3 and 'result' in response, response
    send({'jsonrpc':'2.0', 'method':'exit'})
    assert proc.wait(timeout=20) == 0
finally:
    if proc.poll() is None:
        proc.kill()
        proc.wait()
print('All release executables and syntax, formatting, lint, and LSP checks passed')
PY
    runHook postCheck
  '';
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin"
    cp -p bin/* "$out/bin/"
    runHook postInstall
  '';
  # Preserve the upstream signatures and executable bytes.
  dontStrip = true;
  dontFixup = true;
  meta = {
    description = "SystemVerilog developer tools";
    homepage = "https://github.com/chipsalliance/verible";
    license = pkgs.lib.licenses.asl20;
    platforms = [ "aarch64-darwin" ];
  };
}

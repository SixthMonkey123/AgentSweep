"""Run a native Codex binary against synthetic fixtures and a loopback Responses server only."""
import http.server
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import threading

requests = []


class Mock(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(b'{"models":[]}')

    def do_POST(self):
        payload = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        requests.append((self.path, payload))
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.end_headers()
        msg = dict(id="msg_1", type="message", role="assistant", content=[
            dict(type="output_text", text='{"keep":1,"reason":"fixture-ok"}')])
        for event in [
            dict(type="response.created", response=dict(id="resp_1")),
            dict(type="response.output_item.added", item=msg, output_index=0),
            dict(type="response.output_item.done", item=msg, output_index=0),
            dict(type="response.completed", response=dict(id="resp_1", status="completed", output=[msg])),
        ]:
            self.wfile.write(('data: ' + json.dumps(event) + '\n\n').encode())


with http.server.HTTPServer(('127.0.0.1', 0), Mock) as server, tempfile.TemporaryDirectory() as d:
    threading.Thread(target=server.serve_forever, daemon=True).start()
    root = Path(d).resolve()
    ch = root / '.codex'
    (ch / 'skills' / 'test').mkdir(parents=True)
    (ch / 'AGENTS.md').write_text('PRIVATE_MARKER_doc')
    (ch / 'config.toml').write_text('developer_instructions="PRIVATE_MARKER_config"')
    (ch / 'skills' / 'test' / 'SKILL.md').write_text('---\nname: test\ndescription: PRIVATE_MARKER\n---\n')
    conf = json.loads(Path('Resources/CodexReview.json').read_text())
    conf['arguments'][-1:] = ['-c', 'model_provider="localtest"', '-c',
        f'model_providers.localtest={{name="localtest",base_url="http://127.0.0.1:{server.server_port}/v1",wire_api="responses",requires_openai_auth=false}}', '-']
    policy = root / 'test.json'
    policy.write_text(json.dumps(conf))
    exe = str(Path(sys.argv[1]).resolve())
    def run(test, cli=exe):
        subprocess.run(['.build/test-cli', cli, root, policy, test], check=True, timeout=22)
    run('unavailable')
    (ch / 'auth.json').write_text('{}')
    run('failed', '/usr/bin/false')
    requests.clear()
    run('success')
    assert len(requests) == 1 and requests[0][0] == '/v1/responses'
    data = requests[0][1]
    body = json.dumps(data, ensure_ascii=False)
    assert 'PRIVATE_MARKER' not in body and str(ch) not in body
    assert '#1 bytes=8192' in body and '合成样本' in body and 'additionalProperties' in body
    requests.clear()
    run('success')
    assert len(requests) == 1
    run('timeout')
    print('PASS single loopback request, schema, UTF-8, no personal instructions, skills or config')

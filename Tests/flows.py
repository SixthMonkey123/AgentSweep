import os, sys, json, subprocess, tempfile, pathlib, time, unittest, zipfile
from pathlib import Path

engine = str(Path(sys.argv.pop(1)).resolve())
class Flows(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.home=Path(self.tmp.name)
        self.env=dict(os.environ, HOME=str(self.home), USERPROFILE=str(self.home), CODEX_HOME=str(self.home/'.codex'), DSH_HOME=str(self.home/'.dsh'))
    def call(self,*args,data=None):
        out=subprocess.check_output([engine,*map(str,args)],input=json.dumps(data).encode(),env=self.env)
        if args[0]=='hook':
            self.assertEqual(out,b'')
            return
        ans=json.loads(out)
        self.assertNotIn('error',ans)
        return ans
    def test_hooks(self):
        for name,path in [('Codex','.codex/hooks.json'),('WorkBuddy','.workbuddy/settings.json'),('WorkBuddyAI','.workbuddy-ai/settings.json'),('Antigravity','.gemini/config/hooks.json')]:
            f=self.home/path
            f.parent.mkdir(parents=True)
            base={'hooks':{'Stop':[{'hooks':[{'command':'existing'}]}]},'other':123}
            f.write_text(json.dumps(base))
            for _ in range(2):self.call('enable',name)
            self.assertEqual(f.read_text().count('hook '+name+'"'),2 if name=='Antigravity' else (7 if name=='Codex' else 8))
            def emit(event,sid='a',turn='1'):
                self.call('hook',name,data=dict(hookEventName=event,conversationId=sid,turn_id=turn,cwd=str(self.home),prompt='SECRETINPUT'))
            emit('UserPromptSubmit')
            emit('UserPromptSubmit','b')
            emit('PermissionRequest','b')
            emit('Stop')
            emit('Stop')
            get=lambda:sorted(t['status'] for t in self.call('board')['tasks'])
            self.assertEqual(get(),['checking','ended'])
            emit('UserPromptSubmit',turn='2')
            emit('Stop')
            self.assertEqual(get(),['checking','running'])
            emit('Interrupt',turn='2')
            self.assertEqual(get(),['checking','interrupted'])
            self.assertNotIn('SECRETINPUT',(self.home/'.agentsweep/tasks.json').read_text())
            self.call('disable',name)
            self.assertEqual(json.loads(f.read_text()),base)
            self.assertEqual(get(),[])
    def test_stop_reason_and_waiting_expiry(self):
        self.call('enable','Antigravity')
        def send(name,**extra):
            self.call('hook','Antigravity',data=dict(hookEventName=name,conversationId="main",**extra))
        def status():
            return self.call('board')['tasks'][0]['status']
        for i,(payload,expected) in enumerate([
            (dict(error=""),'ended'),(dict(error=False),'ended'),(dict(error={}), 'ended'),
            (dict(terminationReason='USER_CANCELED',error='canceled'),'interrupted'),
            (dict(terminationReason='NO_TOOL_CALL',error=''),'ended'),
            (dict(terminationReason='ERROR'),'failed'),(dict(error='failure'),'failed'),
            (dict(terminationReason='OTHER'),'unknown')]):
            send('PreInvocation',turnId=str(i))
            send('Stop',turnId=str(i),**payload)
            self.assertEqual(status(),expected)
        send('PreInvocation',turnId='new')
        send('Stop',turnId='1')
        self.assertEqual(status(),'running')
        send('PreToolUse',toolName='AskUserQuestion')
        self.assertEqual(status(),'waiting')
        path=self.home/'.agentsweep/tasks.json'
        obj=json.loads(path.read_text())
        obj['tasks'][0]['time']-=1801
        path.write_text(json.dumps(obj))
        self.assertEqual(status(),'unknown')
        send('Stop',turnId='new')
        self.assertEqual(status(),'ended')

    def test_local_codex(self):
        f=self.home/'.codex/sessions/2026/12/22/rollout-test.jsonl'
        f.parent.mkdir(parents=True)
        def append(kind,**payload):
            with f.open('a') as h:
                h.write(json.dumps(dict(type=kind,payload=payload))+'\n')
        stamp=int(time.time())
        append('session_meta',id='main',source='vscode',cwd=str(self.home))
        append('event_msg',type='task_started',turn_id='a',started_at=stamp)
        self.assertEqual(self.call('board')['tasks'],[])
        self.assertEqual(self.call('enable','Codex')['tasks'][0]['status'],'running')
        self.call('hook','Codex',data=dict(session_id='main',turn_id='a',hook_event_name='PreToolUse',tool_name='request_user_input'))
        append('event_msg',type='token_count')
        self.assertEqual(self.call('board')['tasks'][0]['status'],'waiting')
        # Completion must not predate a hook that crossed a wall-clock second.
        append('event_msg',type='task_complete',turn_id='a',started_at=stamp,completed_at=int(time.time()),last_agent_message='PRIVATE')
        t,=self.call('board')['tasks']
        self.assertEqual((t['status'],t['evidence']),('ended','session'))
        self.assertNotIn('PRIVATE',(self.home/'.agentsweep/tasks.json').read_text())
        self.call('dismiss',t['key'])
        append('event_msg',type='token_count')
        self.assertEqual(self.call('board')['tasks'],[])
        self.call('disable','Codex')
        self.assertEqual(self.call('board')['tasks'],[])

    def test_deepseek(self):
        f=self.home/'.dsh/sessions/example/session.v1.jsonl'
        f.parent.mkdir(parents=True)
        f.write_text('{"type":"turn/start","data":{"turn":1}}\n{"type":"turn/end","data":{"reason":{"kind":"completed"}}}\n')
        self.assertEqual(self.call('enable','DeepSeek')['tasks'][0]['status'],'ended')
        self.call('dismiss',self.call('board')['tasks'][0]['key'])
        self.assertFalse(self.call('board')['tasks'])


    def scan(self,n,query='',since=0,until=0):
        return self.call('scan',n,query,since,until,self.home)
    def test_paths_and_copies(self):
        a=self.home/'提案.pptx'
        a.write_bytes(b'abcd')
        (self.home/'abc').write_bytes(b'abcd')
        (self.home/'abc2').write_bytes(b'abce')
        os.link(a,self.home/'alias')
        if os.name!='nt':os.symlink(self.home,self.home/'loop')
        self.assertEqual(self.scan(1)['total'],2)
        self.assertEqual(self.scan(0,'提案')['total'],1)
        self.assertEqual(self.scan(5,'',int(time.time())-60,int(time.time())+1)['total'],4)
        self.assertEqual(self.scan(5,'',1,2)['total'],0)
    def test_documents(self):
        for ext in ['docx','pptx']:
            for i,txt in enumerate(['客户需要的文件版本A','客户需要的文件版本B']):
                with zipfile.ZipFile(self.home/('提案_%d.'%i+ext),'w',zipfile.ZIP_DEFLATED) as doc:
                    doc.writestr('word/document.xml' if ext=='docx' else 'ppt/slides/slide1.xml','<w:p><w:t>'+txt+'</w:t></w:p>')
        result=self.scan(3)
        self.assertEqual(result['total'],4)
        self.assertEqual(sum('Δ 1 [1]' in f['detail'] for f in result['rows']),2)
    def test_images(self):
        import struct,zlib
        def chunk(tag,data):
            return struct.pack('!I',len(data))+tag+data+struct.pack('!I',zlib.crc32(tag+data))
        for n,color in [(24,b'\xff\0\0'),(32,b'\xff\0\0'),(64,b'\0\xff\0')]:
            data=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('!IIBBBBB',n,n,8,2,0,0,0))
            data+=chunk(b'IDAT',zlib.compress((b'\0'+color*n)*n))+chunk(b'IEND',b'')
            (self.home/('%d.png'%n)).write_bytes(data)
        (self.home/'bad.png').write_bytes(b'broken')
        r=self.scan(2)
        self.assertEqual(r['total'],2)
        self.assertEqual(r['skipped'],1)
    @unittest.skipUnless(__import__('shutil').which('ffmpeg'),'no ffmpeg')
    def test_videos(self):
        for width,color in [(64,'red'),(128,'red'),(96,'blue')]:
            subprocess.run(['ffmpeg','-loglevel','error','-f','lavfi','-i',f'color=c={color}:s={width}x64:d=3','-c:v','mpeg4',str(self.home/f'{width}.mp4')],check=True)
        self.assertEqual(self.scan(4)['total'],2)
    def test_write_paths(self):
        self.call('enable','WorkBuddy')
        f=self.home/'结果.txt'
        f.touch()
        fields=dict(session_id='abc',cwd=str(self.home))
        self.call('hook','WorkBuddy',data=dict(fields,hook_event_name='UserPromptSubmit'))
        self.call('hook','WorkBuddy',data=dict(fields,hook_event_name='PostToolUse',tool_name='Write',
            tool_input={'file_path':str(f),'content':'EXCLUDE_CONTENT'}))
        board=self.call('board')
        self.assertEqual(board['tasks'][0]['outputs'],[str(f)])
        self.assertNotIn('EXCLUDE_CONTENT',str(board))

    def test_invalid_config(self):
        f=self.home/'.codex/hooks.json'
        f.parent.mkdir()
        f.write_text('not JSON')
        with self.assertRaises(AssertionError):self.call('enable','Codex')
        self.assertEqual(f.read_text(),'not JSON')


if __name__=='__main__':unittest.main()

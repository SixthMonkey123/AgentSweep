"""Aggregate the upstream notices shipped with all locked Rust crates."""
from pathlib import Path
import json,subprocess
root=Path(__file__).resolve().parents[1]
packages=json.loads(subprocess.check_output(['cargo','metadata','--locked','--format-version','1'],cwd=root/'Engine'))['packages']
out=root/'Resources'/'RustNotices.txt'
texts={}
with out.open('w',encoding='utf-8',newline='\n') as f:
    for pkg in sorted(packages,key=lambda p:p['name']):
        if not pkg['source']:continue
        name=pkg['name']+' '+pkg['version']
        print(name,pkg['license'],file=f)
        folder=Path(pkg['manifest_path']).parent
        paths=sorted(p for p in folder.iterdir() if p.is_file() and p.name.lower().startswith(('license','notice','copyright','copying')))
        assert paths,name
        for p in paths:
            content=p.read_text(encoding='utf-8',errors='replace').strip()
            texts.setdefault('\n'.join(line.rstrip() for line in content.splitlines()),[]).append(name+' / '+p.name)
    for content,names in texts.items():
        print('\n'+'='*72,'\n'+'\n'.join(names),'\n'+content,sep='',file=f)

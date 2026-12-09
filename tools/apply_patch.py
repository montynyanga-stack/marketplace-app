import re, sys, os

def fail(msg):
    print('PATCH FAILED: ' + msg)
    sys.exit(1)

text = open('patch.txt', encoding='utf-8').read().replace('\r\n', '\n')
ops = []
cur = None
for ln in text.split('\n'):
    m = re.match(r'^@@(FILE|APPEND|EDIT) (\S+)\s*$', ln)
    if m:
        cur = {'kind': m.group(1), 'path': m.group(2), 'lines': []}
        ops.append(cur)
    elif ln.strip() == '@@END':
        cur = None
    elif cur is not None:
        cur['lines'].append(ln)

if not ops:
    fail('no @@FILE, @@APPEND or @@EDIT sections found')

files = {}

def read(path):
    if path in files:
        return files[path]
    if not os.path.exists(path):
        fail('file not found: ' + path)
    files[path] = open(path, encoding='utf-8').read()
    return files[path]

for op in ops:
    p = op['path']
    if p.startswith('/') or '..' in p or p.startswith('.git'):
        fail('path not allowed: ' + p)
    body = '\n'.join(op['lines']).strip('\n')
    if op['kind'] == 'FILE':
        files[p] = body + '\n'
    elif op['kind'] == 'APPEND':
        files[p] = read(p).rstrip('\n') + '\n\n' + body + '\n'
    else:
        src = read(p)
        mode = None
        old = []
        new = []
        count = 0
        for l in op['lines']:
            if l == '<<<<':
                mode = 'old'
                old = []
                new = []
            elif l == '====' and mode == 'old':
                mode = 'new'
            elif l == '>>>>' and mode == 'new':
                o = '\n'.join(old)
                n = '\n'.join(new)
                found = src.count(o)
                if found != 1:
                    fail('%s: text must appear exactly once, found %d: %s'
                         % (p, found, o[:80]))
                src = src.replace(o, n)
                count += 1
                mode = None
            elif mode == 'old':
                old.append(l)
            elif mode == 'new':
                new.append(l)
        if count == 0:
            fail('no edit blocks in ' + p)
        files[p] = src

for p, c in files.items():
    d = os.path.dirname(p)
    if d:
        os.makedirs(d, exist_ok=True)
    with open(p, 'w', encoding='utf-8', newline='\n') as f:
        f.write(c)
    print('updated ' + p)

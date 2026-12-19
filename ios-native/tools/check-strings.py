#!/usr/bin/env python3
"""Checks that every L("…") string of the app has an English translation in Localizable.xcstrings.

Run from anywhere: python3 ios-native/tools/check-strings.py
Keys are the French text; an interpolated value becomes %lld when it looks like an Int
(a count, Int(...), bpm…) and %@ otherwise — the same keys Swift builds at run time.
If a key is reported missing although it is in the catalog, the guess of %lld/%@ is probably wrong:
check the type of the interpolated value (only String and Int are supported).
"""
import re, os, sys, json
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'AudioCompanion')
def literals(src):
    r"""Yield (start,end,content) of top-level Swift string literals (single-line), handling \( ) nesting."""
    i=0;n=len(src)
    while i<n:
        c=src[i]
        if src.startswith('//',i):
            j=src.find('\n',i); i=n if j<0 else j; continue
        if src.startswith('/*',i):
            j=src.find('*/',i); i=n if j<0 else j+2; continue
        if c=='"':
            if src.startswith('"""',i):
                j=src.find('"""',i+3); i=j+3; continue
            s=i; i+=1; depth=0
            while i<n:
                ch=src[i]
                if ch=='\\' and i+1<n and src[i+1]=='(':
                    # skip interpolation with nested parens & strings
                    i+=2; d=1
                    while d>0:
                        ch2=src[i]
                        if ch2=='"':
                            # nested literal
                            i+=1
                            while src[i]!='"':
                                if src[i]=='\\': i+=1
                                i+=1
                        elif ch2=='(': d+=1
                        elif ch2==')': d-=1
                        i+=1
                    continue
                if ch=='\\': i+=2; continue
                if ch=='"': break
                i+=1
            yield s,i+1,src[s+1:i]
            i+=1; continue
        i+=1
INT_NAMES={'n','stale','NotesClock.staleDays','s.bpm','recorder.bpm','bpm','channels','list.count','ideas.ideas.count','r.zones.count'}
def kind(expr):
    e=expr.strip()
    if e in INT_NAMES or e.startswith('Int(') or e.endswith('.count') or e.startswith('barNumber(') or e.startswith('min(Int('): return '%lld'
    return '%@'
def split_interp(c):
    """return list of ('lit',text) / ('expr',text)"""
    out=[];i=0;buf=''
    while i<len(c):
        if c.startswith('\\(',i):
            if buf: out.append(('lit',buf)); buf=''
            i+=2;d=1;j=i
            while d>0:
                ch=c[j]
                if ch=='"':
                    j+=1
                    while c[j]!='"':
                        if c[j]=='\\': j+=1
                        j+=1
                elif ch=='(': d+=1
                elif ch==')': d-=1
                j+=1
            out.append(('expr',c[i:j-1])); i=j; continue
        if c[i]=='\\':
            nxt=c[i+1]
            if nxt=='u':
                m=re.match(r'\\u\{([0-9A-Fa-f]+)\}',c[i:]); buf+=chr(int(m.group(1),16)); i+=len(m.group(0)); continue
            buf+={'n':'\n','t':'\t','"':'"','\\':'\\'}[nxt]; i+=2; continue
        buf+=c[i]; i+=1
    if buf: out.append(('lit',buf))
    return out
def collect():
    keys={}
    for dp,_,fs in os.walk(ROOT):
        for f in sorted(fs):
            if not f.endswith('.swift'): continue
            p=os.path.join(dp,f); src=open(p).read()
            for m in re.finditer(r'(?<![A-Za-z0-9_.])L\("',src):
                s=m.end()-1
                _,_,c=next(literals(src[s:]))
                parts=split_interp(c)
                key=''.join(t if k=='lit' else kind(t) for k,t in parts)
                keys.setdefault(key,[]).append(os.path.relpath(p,ROOT)+':'+str(src.count('\n',0,s)+1))
    return keys

if __name__=='__main__':
    cat=json.load(open(os.path.join(ROOT,'Localizable.xcstrings')))['strings']
    keys=collect(); bad=0
    for k,where in sorted(keys.items()):
        en=cat.get(k,{}).get('localizations',{}).get('en')
        if not en:
            bad+=1; print('Missing English:', repr(k), '·', where[0])
    print(f"{len(keys)} strings in code, {len(cat)} in Localizable.xcstrings, {bad} without English")
    sys.exit(1 if bad else 0)

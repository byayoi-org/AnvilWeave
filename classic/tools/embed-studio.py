"""Keep the offline editor self-contained when changing studio.js."""
import argparse
from pathlib import Path

if __name__ == '__main__':
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--check',action='store_true')
    options=cli.parse_args()
    root=Path(__file__).resolve().parents[1]
    page=root/'artist-tool.html'
    data=page.read_text(encoding='utf-8')
    script=(root/'studio.js').read_text(encoding='utf-8')
    start,end='/* begin-studio */\n','\n/* end-studio */'
    if data.count(start)!=1 or data.count(end)!=1 or '</script' in script.lower():
        cli.error('Check the studio markers and embedded source')
    i,j=data.index(start)+len(start),data.index(end)
    if j<=i:cli.error('Incorrect marker order')
    if data[i:j]!=script:
        if options.check:cli.error('Rebuild the offline editor with tools/embed-studio.py')
        with page.open('w',encoding='utf-8',newline='\n') as f:
            f.write(data[:i]+script+data[j:])
    print('PASS inline wardrobe source matches studio.js')

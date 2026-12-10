#!/usr/bin/env python3
"""Costruisce le versioni "pronte da portare via" del gioco a partire dalla cartella gioco/.

  python3 strumenti/costruisci.py            -> dist/GT_Racing_Motorsport.html  (un solo file, si apre col doppio clic)
  python3 strumenti/costruisci.py --desktop  -> desktop/app/  (la stessa pagina con Three.js in locale, per l'app desktop: funziona anche senza internet)

Per --desktop serve Three.js r128 in node_modules/three (npm i three@0.128.0), come fa GitHub da solo.
"""
import base64, glob, json, os, shutil, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
G = os.path.join(ROOT, 'gioco')

def read(p): return open(os.path.join(G, p), encoding='utf8').read()

def single_file():
    h = read('index.html')
    files = ['models/rally7.json', 'models/tree.json', 'content/manifest.json', 'vendor/supabase.js'] + \
            [os.path.relpath(f, G).replace('\\', '/') for f in sorted(glob.glob(os.path.join(G, 'content/packs/*.json')))]
    emb = {k: read(k) for k in files if os.path.exists(os.path.join(G, k))}
    js = '<script>window.__EMB=' + json.dumps(emb).replace('</', '<\\/') + ';</script>\n'
    img = base64.b64encode(open(os.path.join(G, 'img/car_top.webp'), 'rb').read()).decode()
    h = h.replace("'img/car_top.webp'", "'data:image/webp;base64," + img + "'")
    i = h.rfind('<script>')
    return h[:i] + js + h[i:]

def main():
    if '--desktop' in sys.argv:
        out = os.path.join(ROOT, 'desktop', 'app')
        shutil.rmtree(out, ignore_errors=True); os.makedirs(os.path.join(out, 'vendor', 'three'), exist_ok=True)
        three = os.path.join(ROOT, 'node_modules', 'three')
        shutil.copy(os.path.join(three, 'build', 'three.min.js'), os.path.join(out, 'vendor', 'three', 'three.min.js'))
        shutil.copytree(os.path.join(three, 'examples', 'js'), os.path.join(out, 'vendor', 'three', 'examples', 'js'))
        h = single_file()
        h = h.replace('https://cdnjs.cloudflare.com/ajax/libs/three.js/r128/three.min.js', 'vendor/three/three.min.js')
        h = h.replace('https://cdn.jsdelivr.net/npm/three@0.128.0/examples/js/', 'vendor/three/examples/js/')
        open(os.path.join(out, 'index.html'), 'w', encoding='utf8').write(h)
        print('desktop/app pronto')
    else:
        os.makedirs(os.path.join(ROOT, 'dist'), exist_ok=True)
        p = os.path.join(ROOT, 'dist', 'GT_Racing_Motorsport.html')
        open(p, 'w', encoding='utf8').write(single_file())
        print('creato', p)

if __name__ == '__main__': main()

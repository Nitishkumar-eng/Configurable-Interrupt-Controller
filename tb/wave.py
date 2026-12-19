from pathlib import Path
import csv

rows=list(csv.DictReader(Path('build/samples.csv').read_text().splitlines()))
assert len(rows)==15
svg=['<svg xmlns="http://www.w3.org/2000/svg" width="940" height="355" viewBox="0 0 940 355">',
     '<title>Source 1 queues a rising edge while active</title>',
     '<rect width="940" height="355" rx="12" fill="#11283e"/>']
def label(x,y,text,color="#e7f3ff",size=16):
    svg.append(f'<text x="{x}" y="{y}" font-family="monospace" font-size="{size}" fill="{color}">{text}</text>')

label(20,34,"SOURCE 1   /   EDGE DURING SERVICE","#83e4cd",19)
label(625,34,"Before each rising edge")
for i,row in enumerate(rows):
    x=134+i*52
    cycle=int(row['cycle'])
    fill='#245469' if 10<=cycle<=15 else '#1d4b48' if cycle in (16,17) else '#19334c'
    svg.append(f'<rect x="{x}" y="50" width="51" height="241" fill="{fill}"/>')
    label(x+15,74,cycle)
for j,key in enumerate(rows[0]):
    y=74+34*j
    label(18,y,key)
    if not j:
        continue
    for i,row in enumerate(rows):
        x=134+i*52
        a=y-17*int(rows[max(0,i-1)][key])
        b=y-17*int(row[key])
        svg.append(f'<path d="M{x} {a} V{b} h52" stroke="#8aebd1" fill="none" stroke-width="2.4"/>')
label(18,318,"10   A second edge arrives while active.       15   Software completes ID 1.")
label(18,341,"16   The waiting interrupt becomes visible.     17   A second claim succeeds.")
Path('build/wave.svg').write_text('\n'.join(svg+['</svg>'])+'\n')

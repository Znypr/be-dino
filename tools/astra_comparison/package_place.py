"""Build from the checked-in creature data with python tools/astra_comparison/package_place.py <output.rbxlx>.
Opt-in Studio test build only. No changes to the production project tree.
"""
from pathlib import Path
import sys, gzip
import xml.etree.ElementTree as ET

folder = Path(__file__).resolve().parent
sys.path.insert(0,str(folder.parent))
from build import build

root = ET.fromstring(build()[0])
parent = root.find(".//Item[@class='StarterPlayerScripts']")
def add(parent,kind,name,code):
    obj=ET.SubElement(parent,'Item',{'class':kind,'referent':'RBXComparison'+name})
    props=ET.SubElement(obj,'Properties')
    ET.SubElement(props,'string',name='Name').text=name
    ET.SubElement(props,'ProtectedString',name='Source').text=code
    return obj

script=add(parent,'LocalScript','CreatureComparison',(folder/'Comparison.luau').read_text(encoding='utf8'))
for name in ['Stego','Astra']:
    raw=gzip.decompress((folder.parents[1]/'assets'/'astra_comparison'/(name+'.json.gz')).read_bytes()).decode('ascii')
    for i in range(0,len(raw),140000):
        add(script,'ModuleScript',name+str(i//140000+1),'return [=['+raw[i:i+140000]+']=]')
ET.ElementTree(root).write(sys.argv[1],encoding='utf-8',xml_declaration=True)

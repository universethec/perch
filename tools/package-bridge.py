"""Build a local, dependency-free VSIX from the reviewed Perch files."""
from pathlib import Path
import json, zipfile
base=Path(__file__).resolve().parents[1]
src=base/'Bridge'
p=json.loads((src/'package.json').read_text())
dest=base/'build'/'perch-windows.vsix'
dest.parent.mkdir(exist_ok=True)
manifest=f'''<?xml version="1.0" encoding="utf-8"?>
<PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011">
<Metadata>
<Identity Language="en-US" Id="{p['name']}" Version="{p['version']}" Publisher="{p['publisher']}"/>
<DisplayName>{p['displayName']}</DisplayName>
<Description xml:space="preserve">{p['description']}</Description>
<Categories>Other</Categories>
<Properties>
<Property Id="Microsoft.VisualStudio.Code.Engine" Value="{p['engines']['vscode']}"/>
<Property Id="Microsoft.VisualStudio.Code.ExtensionKind" Value="ui"/>
</Properties>
</Metadata>
<Installation><InstallationTarget Id="Microsoft.VisualStudio.Code"/></Installation>
<Dependencies/>
<Assets><Asset Type="Microsoft.VisualStudio.Code.Manifest" Path="extension/package.json" Addressable="true"/></Assets>
</PackageManifest>'''
types='''<?xml version="1.0" encoding="utf-8"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
<Default Extension="json" ContentType="application/json"/>
<Default Extension="js" ContentType="application/javascript"/>
<Default Extension="vsixmanifest" ContentType="text/xml"/>
<Default Extension="txt" ContentType="text/plain"/>
</Types>'''
with zipfile.ZipFile(dest,'w',compression=zipfile.ZIP_DEFLATED) as z:
    z.writestr('extension.vsixmanifest',manifest)
    z.writestr('[Content_Types].xml',types)
    for name in ['package.json','extension.js','foreground.js']:
        z.write(src/name,'extension/'+name)
    z.write(base/'LICENSE','extension/LICENSE.txt')
print(dest.name)

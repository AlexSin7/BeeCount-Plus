import re,sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from local_identity import load_identity
bundle, name = load_identity()
from PIL import Image,ImageDraw
root=Path(sys.argv[1]); version,build=sys.argv[2:]
old='com.tntlikely.beecount'; new=bundle
for name in ['ios/Flutter/Release.xcconfig','ios/Runner.xcodeproj/project.pbxproj','ios/Runner/Info.plist','ios/Runner/Runner.entitlements','ios/BeeCountWidgetExtension.entitlements','lib/main.dart','lib/services/platform/app_link_service.dart','packages/flutter_cloud_sync_icloud/ios/Classes/ICloudManager.swift']:
 p=root/name
 s=p.read_text().replace(old,new).replace('APP_DISPLAY_NAME=蜜蜂记账','APP_DISPLAY_NAME=账本实验室').replace('<string>beecount</string>','<string>ledgerlabplus</string>').replace("String scheme = 'beecount'", "String scheme = 'ledgerlabplus'")
 p.write_text(s)
for p in (root/'ios/BeeCountWidget').glob('*.swift'):
 p.write_text(p.read_text().replace(old,new).replace('beecount://','ledgerlabplus://'))
for p in (root/'ios/Runner').glob('*.lproj/InfoPlist.strings'):
 title='Ledger Lab' if 'en.lproj' in str(p) else ('帳本實驗室' if 'Hant' in str(p) else '账本实验室')
 p.write_text(re.sub(r'("CFBundle(?:Display)?Name"\s*=\s*)"[^"]*"',lambda m:m[1]+'"'+title+'"',p.read_text()))
p=root/'pubspec.yaml';p.write_text(re.sub(r'^version: .*$',f'version: {version}+{build}',p.read_text(),count=1,flags=re.M))
im=Image.new('RGB',(1024,1024),'#123534');d=ImageDraw.Draw(im)
d.rounded_rectangle((177,162,811,865),100,fill='#81DEC1');d.rounded_rectangle((229,209,852,826),84,fill='#FCF6E2');d.rounded_rectangle((320,315,680,369),27,fill='#123534');d.rounded_rectangle((320,439,546,492),26,fill='#123534');d.ellipse((523,510,932,919),fill='#F4B844');d.rounded_rectangle((607,682,849,747),28,fill='#123534');d.rounded_rectangle((696,594,760,835),28,fill='#123534');im.save(root/'icon.png')
for p in (root/'ios/Runner/Assets.xcassets/AppIcon.appiconset').glob('*.png'):
 with Image.open(p) as img:size=img.size
 im.resize(size,Image.Resampling.LANCZOS).save(p)

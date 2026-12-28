import datetime, hashlib, json, os, plistlib, re, secrets, shutil, subprocess, sys, tempfile, zipfile
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from local_identity import load_identity
bundle, name = load_identity()

root=Path(__file__).resolve().parents[1]
state=Path.home()/'Library/Application Support/LedgerLabFeed'
os.umask(0o077)
state.mkdir(parents=True,exist_ok=True)
keyfile=state/'path'
if not keyfile.exists():
    with keyfile.open('x') as f:f.write(secrets.token_urlsafe(32))
key=keyfile.read_text().strip()
if not re.fullmatch('[A-Za-z0-9_-]{43}',key):raise SystemExit('订阅路径格式错误')

def check(ok,msg):
    if not ok:raise SystemExit(msg)

def sha(b):return hashlib.sha256(b).hexdigest()

def inspect(ipa):
    with zipfile.ZipFile(ipa) as z:
        check(z.testzip() is None,'IPA 损坏')
        prefix='Payload/Runner.app/'
        check(all(n.startswith('Payload/') and '..' not in Path(n).parts and not n.endswith(('.mobileprovision','.p12','.pem','.db','.sqlite')) for n in z.namelist()),'归档范围异常')
        for n in ['Runner','Frameworks/App.framework/App','Frameworks/Flutter.framework/Flutter','LICENSE','NOTICE.md']:check(z.getinfo(prefix+n).file_size>0,n)
        app=plistlib.loads(z.read(prefix+'Info.plist'))
        check(app['CFBundleIdentifier']==bundle and app['CFBundleURLTypes'][0]['CFBundleURLSchemes']==['ledgerlabplus'],'应用身份错误')
        scene=app.get('UIApplicationSceneManifest',{}).get('UISceneConfigurations',{}).get('UIWindowSceneSessionRoleApplication',[])
        check(scene and scene[0].get('UISceneClassName')=='UIWindowScene' and scene[0].get('UISceneDelegateClassName')=='Runner.LedgerSceneDelegate','iOS 27 需要有效的窗口场景配置')
        check(b'LedgerSceneDelegate' in z.read(prefix+'Runner') and 'UIMainStoryboardFile' not in app,'缺少场景代理或仍在重复加载主窗口')
        ext=plistlib.loads(z.read(prefix+'PlugIns/BeeCountWidgetExtension.appex/Info.plist'))
        check(ext['CFBundleIdentifier']==bundle+'.BeeCountWidgetExtension' and all(app[k]==ext[k] for k in ['CFBundleShortVersionString','CFBundleVersion']),'扩展身份或版本错误')
        return app

def stage(ipa,notes):
    p=inspect(ipa); v=p['CFBundleShortVersionString']; b=int(p['CFBundleVersion'])
    check(re.fullmatch(r'\d+\.\d+\.\d+',v) and ipa.name==f'LedgerLab-{v}.ipa','版本格式错误')
    check(ipa.stat().st_size<=25*1024*1024,'超出单文件上限，未部署')
    folder=root/'.run'/'feed';folder.mkdir(exist_ok=True)
    assets=folder/'assets';assets.mkdir(exist_ok=True)
    meta=assets/'apps.json'; icon='BASE/icon.png'
    versions=[]
    if meta.exists():versions=json.loads(meta.read_text())['apps'][0]['versions']
    if versions:
        last=versions[0]['version'];check(tuple(map(int,v.split('.')))>=tuple(map(int,last.split('.'))),'禁止降级')
        if v==last:
            check(sha(ipa.read_bytes())==sha((assets/ipa.name).read_bytes()),'同版本不同内容，请递增版本')
            versions=versions[1:]
    shutil.copyfile(ipa,assets/ipa.name);shutil.copyfile(ipa.parent/'icon.png',assets/'icon.png')
    dt=datetime.datetime.fromtimestamp(ipa.stat().st_mtime,datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
    url='BASE/'+ipa.name
    version=dict(version=v,date=dt,size=ipa.stat().st_size,minOSVersion=p['MinimumOSVersion'],downloadURL=url,localizedDescription=notes)
    permissions=dict(entitlements=['com.apple.security.application-groups','com.apple.developer.icloud-container-identifiers','com.apple.developer.icloud-services','com.apple.developer.ubiquity-container-identifiers'],privacy={k:value for k,value in p.items() if k.endswith('UsageDescription')})
    item=dict(name='账本实验室',bundleIdentifier=bundle,developerName='Ledger Lab · 非官方测试',iconURL=icon,tintColor='#123534',localizedDescription='基于 BeeCount 的非官方个人测试版。仅用合成账单，请勿连接生产同步。我的 → 图层按钮开启多币种及自适应布局。换汇仅试算。',versions=[version]+versions,version=v,versionDate=dt,versionDescription=notes,downloadURL=url,size=ipa.stat().st_size,appPermissions=permissions)
    data=dict(name='账本实验室 · 私人测试',identifier=bundle+'.source',sourceURL='BASE/apps.json',iconURL=icon,website='https://github.com/AlexSin7/BeeCount-Plus',apps=[item],news=[])
    meta.write_text(json.dumps(data,ensure_ascii=False,indent=2))
    shutil.copyfile(root/'sidestore/worker.js',folder/'worker.js')
    config=dict(name=name,main='worker.js',compatibility_date='2026-01-01',workers_dev=True,preview_urls=False,observability={'enabled':False},assets={'directory':'./assets','binding':'ASSETS','run_worker_first':True},vars={'LINK_HASH':sha(key.encode())})
    (folder/'wrangler.json').write_text(json.dumps(config))
    check(set(x.name for x in assets.iterdir())=={'apps.json','icon.png'}|{x['downloadURL'].split('/')[-1] for x in item['versions']},'目录包含意外文件')
    print('已核验版本',v,b,sha(ipa.read_bytes()))

def verify(base):
    import qrcode
    check(re.fullmatch('https://'+name+r'\.[a-z0-9-]+\.workers\.dev',base),'域名错误')
    private=base+'/'+key
    assets=root/'.run/feed/assets'
    def fetch(url,status=200):
        with tempfile.TemporaryFile() as f:
            res=subprocess.run(['curl','-s','--max-time','100','--retry','2','--config','-','-w','%{stderr}%{http_code}'],input=('url = "'+url+'"\n').encode(),stdout=f,stderr=subprocess.PIPE)
            check(res.returncode==0 and res.stderr.decode()==str(status),'远程回读失败 '+str(res.returncode)+' '+res.stderr.decode()[-3:]);f.seek(0);return f.read()
    url=private+'/apps.json'
    data=json.loads(fetch(url));check(data==json.loads((assets/'apps.json').read_text().replace('BASE/',private+'/')),'源文件不匹配')
    app=data['apps'][0];ver=app['versions'][0]
    for path in ['apps.json','icon.png',ver['downloadURL'].split('/')[-1]]:
        fetch(base+'/'+path,404);fetch(base+'/'+'x'*43+'/'+path,404)
    check(fetch(app['iconURL'])==(assets/'icon.png').read_bytes(),'图标不符')
    payload=fetch(ver['downloadURL']);check(len(payload)==ver['size'] and payload==(assets/('LedgerLab-'+ver['version']+'.ipa')).read_bytes(),'下载文件不符')
    out=root/'artifacts/SideStore';out.mkdir(exist_ok=True)
    (out/'订阅地址.txt').write_text(url+'\n');qrcode.make('sidestore://source?url='+url).save(out/'扫码添加.png');qrcode.make(url).save(out/'订阅地址.png')
    (state/'domain').write_text(base);print('远程校验通过',ver['version'],len(payload),sha(payload))

if __name__=='__main__':
    if sys.argv[1]=='stage':stage(Path(sys.argv[2]),sys.argv[3])
    elif sys.argv[1]=='verify':verify(sys.argv[2] if len(sys.argv)>2 else (state/'domain').read_text())
    else:raise SystemExit('stage / verify')

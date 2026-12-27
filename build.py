"""Build locally with the unmodified 26.4.1 libraries installed by Prism on Apple Silicon."""
from pathlib import Path
import json, os, subprocess, sys
from zipfile import ZipFile, ZIP_DEFLATED
root = Path(__file__).resolve().parent
prism = Path(os.environ.get("PRISM_DIR", Path.home()/"Library/Application Support/ElyPrismLauncher"))
java = Path(os.environ.get("SOLSTICE_JDK", prism/"java/java-runtime-epsilon/jre.bundle/Contents/Home"))/"bin"
libs = prism/"libraries"
client = libs/"com/mojang/minecraft/26.4.1/minecraft-26.4.1-client.jar"
def classpath():
    jars = [client,libs/"net/fabricmc/intermediary/26.4.1/intermediary-26.4.1.jar"]
    for meta in ["net.minecraft/26.4.1","org.lwjgl3/3.4.3-mojang","net.fabricmc.fabric-loader/0.20.1"]:
        for entry in json.loads((prism/("meta/"+meta+".json")).read_text())["libraries"]:
            name = entry["name"]
            if "natives-" in name and "natives-macos-arm64" not in name: continue
            if "netty-transport-native-kqueue" in name or "netty-transport-native-epoll" in name: continue
            group, art, v, *extra = name.split(":")
            file = "-".join([art,v]+extra)+".jar"
            jars.append(libs/group.replace(".","/")/art/v/file)
    for jar in jars:
        if not jar.exists(): raise FileNotFoundError(jar)
    return os.pathsep.join(map(str,jars))
def compile_jar(src, out, cp):
    tmp = src/"build/classes"
    tmp.mkdir(parents=True,exist_ok=True)
    for c in tmp.rglob("*.class"): c.unlink()
    subprocess.run([java/"javac","-proc:none","--release","25","-encoding","UTF-8","-cp",cp,"-d",tmp,*sorted((src/"java").rglob("*.java"))],check=True)
    with ZipFile(out,"w",ZIP_DEFLATED) as z:
        for folder in (tmp,src/"resources"):
            for f in sorted(folder.rglob("*")):
                if f.is_file() and not f.name.startswith("."): z.write(f,f.relative_to(folder))
    print(out)
if __name__=="__main__":
    compile_jar(root,root/"build/Solstice-0.11.0+26.4.1.jar",classpath())

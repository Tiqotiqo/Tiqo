#!/bin/bash
set -e

bundle=build/linux/x64/release/bundle
out=build/linux/package
id=app.inlitx.tiqo
tool=https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage
runtime=https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-x86_64

rm -rf "$out"
mkdir -p "$out/Tiqotiqo" "$out/AppDir/usr/bin"

cp -r "$bundle"/. "$out/Tiqotiqo/"
cp assets/brand/icon.png "$out/Tiqotiqo/$id.png"
tar -C "$out" -czf Tiqotiqo-linux-x64.tar.gz Tiqotiqo

cp -r "$bundle"/. "$out/AppDir/usr/bin/"
cp assets/brand/icon.png "$out/AppDir/$id.png"
cat > "$out/AppDir/$id.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Tiqotiqo
Comment=Tasks, calendar, habits, Focus, notes and studies
Comment[es]=Tareas, calendario, hábitos, Focus, notas y estudios
Exec=tiqo %U
Icon=$id
Terminal=false
Categories=Office;ProjectManagement;Calendar;
StartupWMClass=$id
DESKTOP
ln -s "$id.png" "$out/AppDir/.DirIcon"
ln -s usr/bin/tiqo "$out/AppDir/AppRun"

curl -fsSL -o "$out/appimagetool" "$tool"
curl -fsSL -o "$out/runtime" "$runtime"
chmod +x "$out/appimagetool"
ARCH=x86_64 "$out/appimagetool" --appimage-extract-and-run --runtime-file "$out/runtime" "$out/AppDir" Tiqotiqo-x86_64.AppImage

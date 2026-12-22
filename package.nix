{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  jq,
  jre21_minimal,
  libsecret,
  autoPatchelfHook,
  wrapGAppsHook3,
  makeWrapper,
  coreutils,
  xdg-utils,
  gtk3,
  glib,
  gdk-pixbuf,
  cairo,
  pango,
  atk,
  harfbuzz,
  libepoxy,
  libglvnd,
  libayatana-appindicator,
  libayatana-indicator,
  ayatana-ido,
  libdbusmenu,
  libdbusmenu-gtk3,
  keybinder3,
  libX11,
  libXcursor,
  libXrandr,
  libXinerama,
  libXi,
}:

let
  version = "0.5.12";
  # Include libraries loaded with dlopen, not only ELF DT_NEEDED entries.
  runtimeLibraries = [
    libsecret
    libepoxy
    libglvnd
    libayatana-appindicator
    libayatana-indicator
    ayatana-ido
    libdbusmenu
    libdbusmenu-gtk3
    keybinder3
  ];
in
stdenv.mkDerivation {
  pname = "flclashx";
  inherit version;

  src = fetchurl {
    url = "https://github.com/flclashx/FlClashX/releases/download/v${version}/FlClashX-linux-amd64.deb";
    hash = "sha256-9BXzHSx0icwavdlyHme7fE3uiVmqMzS2MBe0FVirIvw=";
  };

  nativeBuildInputs = [
    dpkg
    jq
    autoPatchelfHook
    wrapGAppsHook3
    makeWrapper
  ];
  buildInputs = [
    stdenv.cc.cc.lib
    gtk3
    glib
    gdk-pixbuf
    cairo
    pango
    atk
    harfbuzz
    libX11
    libXcursor
    libXrandr
    libXinerama
    libXi
  ]
  ++ runtimeLibraries;
  runtimeDependencies = runtimeLibraries;
  # Dart opens the Rust bridge from the Flutter engine with dlopen. The GUI
  # executable's RUNPATH alone is not used for that lookup.
  appendRunpaths = [ "${placeholder "out"}/share/flclashx/lib" ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb -x "$src" unpacked
    runHook postUnpack
  '';
  dontBuild = true;
  dontConfigure = true;
  dontStrip = true;
  # The real GUI must stay an ELF beside FlClashCore. Wrap only the launcher.
  dontWrapGApps = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/flclashx" "$out/bin" "$out/share/applications"
    cp -a unpacked/opt/FlClashX/. "$out/share/flclashx/"
    chmod -R u+w,go-w "$out/share/flclashx"
    chmod 755 "$out/share/flclashx/"{FlClashX,FlClashCore,FlClashXHelperService}

    install -Dm644 unpacked/usr/share/icons/hicolor/256x256/apps/FlClashX.png \
      "$out/share/icons/hicolor/256x256/apps/flclashx.png"
    cp unpacked/usr/share/applications/com.follow.clashx.desktop \
      "$out/share/applications/flclashx.desktop"
    sed -i \
      -e 's|^Exec=.*|Exec=flclashx %u|' \
      -e 's|^Icon=.*|Icon=flclashx|' \
      "$out/share/applications/flclashx.desktop"
    runHook postInstall
  '';

  preFixup = ''
    addAutoPatchelfSearchPath "$out/share/flclashx/lib"
    # libdartjni.so links against libjvm.so.
    addAutoPatchelfSearchPath "${jre21_minimal}/lib/server"
  '';
  postFixup = ''
    makeWrapper "$out/share/flclashx/FlClashX" "$out/bin/flclashx" \
      --chdir "$out/share/flclashx" \
      "''${gappsWrapperArgs[@]}" \
      --prefix PATH : ${
        lib.makeBinPath [
          coreutils
          xdg-utils
        ]
      } \
      --prefix LD_LIBRARY_PATH : "/run/opengl-driver/lib:${lib.makeLibraryPath runtimeLibraries}"
    ln -s flclashx "$out/bin/FlClashX"
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    bundle="$out/share/flclashx"
    for executable in FlClashX FlClashCore FlClashXHelperService; do
      file="$bundle/$executable"
      test -x "$file" && test ! -L "$file" && test ! -u "$file" || exit 1
      test "$(head -c 4 "$file")" = $'\x7fELF'
    done
    # The Helper embeds the hash of the unmodified upstream Core.
    expected=$(jq -er '.coreSha256' "$bundle/manifest.json")
    test "$expected" = "$(sha256sum "$bundle/FlClashCore" | cut -d' ' -f1)"
    test -x "$out/bin/FlClashX"
    test -f "$bundle/lib/librust_api.so"
    patchelf --print-rpath "$bundle/lib/libflutter_linux_gtk.so" | tr ':' '\n' | grep -Fx "$bundle/lib"
    test -f "$out/share/flclashx/lib/libflutter_linux_gtk.so"
    test -f "$out/share/flclashx/lib/libapp.so"
    test -d "$out/share/flclashx/data/flutter_assets"
    test -f "$out/share/flclashx/data/icudtl.dat"
    grep -qx 'Exec=flclashx %u' "$out/share/applications/flclashx.desktop"
    grep -qx 'Icon=flclashx' "$out/share/applications/flclashx.desktop"
    runHook postInstallCheck
  '';

  meta = {
    description = "FlClashX proxy client with Mihomo Core and Linux TUN Helper";
    homepage = "https://github.com/flclashx/FlClashX";
    license = lib.licenses.gpl3Only;
    platforms = [ "x86_64-linux" ];
    mainProgram = "flclashx";
  };
}

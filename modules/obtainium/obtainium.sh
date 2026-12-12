OBT_PKG=dev.imranr.obtainium

# Install the APK and put the export where Obtainium's file picker finds it
obtainium_install() {
  require OBT_APK OBT_CONFIG
  [[ -f $OBT_APK ]]    || die "APK not found: $OBT_APK"
  [[ -f $OBT_CONFIG ]] || die "export not found: $OBT_CONFIG"
  a install -r "$OBT_APK"
  a push "$OBT_CONFIG" /sdcard/Download/obtainium-export.json >/dev/null
  info "obtainium: installed. Import Download/obtainium-export.json from inside the app"
}

# install + open the app, for running it on its own
obtainium_setup() {
  obtainium_install
  a shell monkey -p "$OBT_PKG" -c android.intent.category.LAUNCHER 1 >/dev/null
  info "Opened Obtainium. In it: Import/Export > Import"
}

# "all uninstall" calls this. Obtainium manages your other apps, so it stays installed
obtainium_uninstall() {
  info "obtainium: left installed (uninstall it from the box's Settings if you want)"
}

obtainium_status() {
  if a shell pm list packages | grep -q "$OBT_PKG"; then info "obtainium: installed"
  else info "obtainium: not installed"; fi
}
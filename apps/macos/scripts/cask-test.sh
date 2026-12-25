#!/usr/bin/env bash
# Installs, upgrades and uninstalls the cask in Casks/peony.rb.in with the real Homebrew and sudo, and checks when
# the root helper goes. The app is a stand-in, and so are the helper, its sudoers rule and its run folder, but
# all of them sit at the real paths. So this runs only on a GitHub runner, which is thrown away afterwards.
set -euo pipefail
cd "$(dirname "$0")/.."

refuse() {
  echo "cask-test: $1 On a person's Mac this would replace the installed Peony and remove its helper." >&2
  exit 1
}

[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]] || refuse "This isn't a GitHub runner."

app=/Applications/Peony.app
sudoers=/etc/sudoers.d/peony
helper=/Library/PrivilegedHelperTools/app.peony.helper
run_folder=/var/run/peony
caskroom="$(brew --prefix)/Caskroom/peony"
link="$(brew --prefix)/bin/peony"
for path in "$app" "$sudoers" "$helper" "$run_folder" "$caskroom" "$link"; do
  [[ ! -e "$path" && ! -L "$path" ]] || refuse "$path already exists."
done

export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_ANALYTICS=1 HOMEBREW_NO_ENV_HINTS=1
brew --version

work="$(mktemp -d)"
tap="$(brew --repository)/Library/Taps/peonytest/homebrew-local"
cask=peonytest/local/peony
mkdir -p "$tap/Casks"

# pack <version>: a stand-in Peony of that version, zipped.
pack() {
  local contents="$work/$1/Peony.app/Contents"
  mkdir -p "$contents/MacOS" "$contents/Helpers"
  printf '#!/bin/sh\n' | tee "$contents/MacOS/Peony" > "$contents/Helpers/peony"
  chmod +x "$contents/MacOS/Peony" "$contents/Helpers/peony"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string app.peony.Peony" -c "Add :CFBundleExecutable string Peony" \
    -c "Add :CFBundlePackageType string APPL" -c "Add :CFBundleShortVersionString string $1" \
    -c "Add :CFBundleVersion string $1" "$contents/Info.plist" >/dev/null
  ditto -c -k --keepParent "$work/$1/Peony.app" "$work/Peony-$1.zip"
}
sha() { shasum -a 256 "$work/Peony-$1.zip" | cut -d' ' -f1; }

# offer <version>: the tap now has the cask under test at that version, rendered as package-app.sh does.
offer() {
  sed -e "s/@VERSION@/$1/" -e "s/@SHA256@/$(sha "$1")/" -e "s|^  url .*|  url \"file://$work/Peony-$1.zip\"|" \
    Casks/peony.rb.in > "$tap/Casks/peony.rb"
}

# offer_old <version>: the same, with the uninstall stanza of 0.6.0 and earlier.
offer_old() {
  cat > "$tap/Casks/peony.rb" <<EOF
cask "peony" do
  version "$1"
  sha256 "$(sha "$1")"

  url "file://$work/Peony-$1.zip"
  name "Peony"
  desc "Menu bar switcher that keeps one VPN on at a time"
  homepage "https://github.com/PunGrumpy/peony"

  app "Peony.app"
  binary "#{appdir}/Peony.app/Contents/Helpers/peony"

  uninstall quit:   "app.peony.Peony",
            delete: [
              "/etc/sudoers.d/peony",
              "/Library/PrivilegedHelperTools/app.peony.helper",
              "/var/run/peony",
            ]
end
EOF
}

install_helper() {
  printf '# A stand-in for the rule Peony installs.\n' > "$work/sudoers"
  # sudo refuses to run at all while it can't read a rule.
  sudo visudo -cf "$work/sudoers"
  sudo mkdir -p /etc/sudoers.d /Library/PrivilegedHelperTools "$run_folder"
  sudo install -o root -g wheel -m 0440 "$work/sudoers" "$sudoers"
  sudo install -o root -g wheel -m 0755 /usr/bin/true "$helper"
  sudo touch "$run_folder/tunnel.pid"
  helper_kept
}

# As root, so a folder this user can't read doesn't look empty.
exists() { sudo test -e "$1"; }
helper_kept() { exists "$sudoers" && exists "$helper" && exists "$run_folder/tunnel.pid"; }
# "sudo true" first, or a sudo that no longer works would look like files that are gone.
helper_gone() { sudo true && ! exists "$sudoers" && ! exists "$helper" && ! exists "$run_folder"; }
app_is() { [[ "$(app_version)" == "$1" ]]; }
app_version() {
  /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist" 2>/dev/null || echo none
}
cask_installed() { [[ -d "$caskroom" ]]; }
nothing_left() { [[ ! -e "$app" && ! -e "$caskroom" && ! -L "$link" ]]; }
succeeded() { [[ "$code" == 0 ]]; }
stopped() { [[ "$code" != 0 ]]; }

state() {
  local path
  echo "app: $(app_version)"
  for path in "$sudoers" "$helper" "$run_folder"; do
    if exists "$path"; then echo "there: $path"; else echo "gone:  $path"; fi
  done
  ls -l "$caskroom"/*/ 2>/dev/null || echo "gone:  $caskroom"
}

# run_brew <arguments>: shows what Homebrew prints and what it leaves. Nobody can look at the runner afterwards.
code=0
run_brew() {
  echo
  echo "==> brew $*"
  code=0
  brew "$@" > "$work/output" 2>&1 </dev/null || code=$?
  sed 's/^/  | /' "$work/output"
  echo "exit $code"
  state
}

failures=0
check() {
  local what="$1"
  shift
  if "$@"; then
    echo "ok $what"
  else
    echo "FAIL $what (exit $code)"
    failures=$((failures + 1))
  fi
}

for version in 0.0.1 0.0.2 0.0.3; do pack "$version"; done
offer_old 0.0.1
# Older versions of Homebrew have no trust command and load any tap.
if brew trust --help >/dev/null 2>&1; then brew trust --tap peonytest/local; fi

run_brew install --cask "$cask"
check "the old cask installs" app_is 0.0.1
install_helper
offer 0.0.2
run_brew upgrade --cask "$cask"
check "the upgrade from the old cask works" succeeded
check "it installs the new version" app_is 0.0.2
check "it removes the helper one last time" helper_gone

install_helper
offer 0.0.3
run_brew upgrade --cask "$cask"
check "the next upgrade works" succeeded
check "it installs the new version" app_is 0.0.3
check "it keeps the helper" helper_kept

run_brew reinstall --cask "$cask"
check "a reinstall works" succeeded
check "it keeps the helper" helper_kept

# Not even root can remove an immutable file, so the uninstall stops where a cancelled password prompt stops it.
sudo chflags schg "$sudoers"
run_brew uninstall --cask "$cask"
check "an uninstall that can't remove the helper says so" stopped
check "the helper is still there" helper_kept
check "Homebrew still has the cask, so the same command can run again" cask_installed
run_brew uninstall --cask "$cask"
check "it stops the same way when nothing has changed" stopped
check "the helper is still there" helper_kept
sudo chflags noschg "$sudoers"
run_brew uninstall --cask "$cask"
check "the same command finishes once it can" succeeded
check "it removes the helper" helper_gone
check "it leaves nothing else behind" nothing_left

run_brew install --cask "$cask"
run_brew uninstall --cask "$cask"
check "an uninstall with no helper works" succeeded
check "it leaves nothing behind" nothing_left

run_brew install --cask "$cask"
install_helper
run_brew uninstall --cask --zap "$cask"
check "a zap works" succeeded
check "it removes the helper" helper_gone
check "it leaves nothing else behind" nothing_left

echo
if (( failures > 0 )); then
  echo "cask-test: $failures checks failed." >&2
  exit 1
fi
echo "cask-test: all checks passed"

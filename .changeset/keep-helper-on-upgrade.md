---
"@peony/macos": patch
---

Upgrading Peony with Homebrew no longer removes its helper, so you aren't asked for your password after every upgrade. The upgrade to this version still removes it one last time, so Homebrew and Peony each ask once more. After that, Peony asks only when the helper itself changes. `brew uninstall peony` still removes the helper, and if you cancel its password prompt, running it again finishes the job. If you are still asked after each upgrade, allow your terminal in System Settings > Privacy & Security > App Management.

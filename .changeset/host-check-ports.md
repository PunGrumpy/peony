---
"@peony/macos": patch
---

Host checks show the port when it isn't 443, and two ports on one host each show their own result. An IPv6 address is checked as a whole, not with its last part read as a port. Write `[2001:db8::1]:22` to give it one.

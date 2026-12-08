---
bump: patch
---

### Fixed

- The setup skill now says correctly that the Python packages are installed at session start only when the install_python_deps_enabled option is on (it is off by default), and it names both plugin options. The produce skill no longer says the session-start hook always installs them.
- The learn-style skill calls the rotoscope method's Rendering section a probe record instead of a dated one.

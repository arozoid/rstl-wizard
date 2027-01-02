# rstl-wizard

interactive ratl-based installer for installing [rstl.sway](https://github.com/arozoid/rstl.sway) from the live ISO onto disk as a frugal system

the first screen keeps the original menu (install, try live desktop, network setup, shell, reboot, power off) styled like [rstl-pick](https://github.com/arozoid/rstl-pick). choosing install walks through 8 screens: welcome, network, storage, security, identity, system, software and review

boot files are organized under `/FRUGALS/BOOT/{kernels,modules,firmware}`, with `/FRUGALS/rstl.sway` holding the decompressed rootfs and `/FRUGALS/rescue.rstl` providing a pristine symlinked rescue boot that ignores `upper_changes`

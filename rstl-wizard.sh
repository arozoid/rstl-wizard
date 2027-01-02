#!/bin/sh
# simple interactive shell installer for rstl.sway frugal systems.

set -u

clear_screen() { printf '\033[2J\033[H'; }
hr() { printf '%s\n' '------------------------------------------------------------'; }

ask() { # prompt default
    printf '%s [%s]: ' "$1" "$2"
    IFS= read -r answer || answer=""
    printf '%s\n' "${answer:-$2}"
}

ask_secret() { # prompt
    printf '%s: ' "$1"
    stty -echo 2>/dev/null
    IFS= read -r answer || answer=""
    stty echo 2>/dev/null
    printf '\n'
    printf '%s' "$answer"
}

ask_choice() { # prompt default option...
    prompt=$1; default=$2; shift 2
    printf '%s:\n' "$prompt"
    i=1
    for opt in "$@"; do
        mark=' '
        [ "$opt" = "$default" ] && mark='>'
        printf '  %s %d) %s\n' "$mark" "$i" "$opt"
        i=$((i + 1))
    done
    printf 'choice [%s]: ' "$default"
    IFS= read -r pick || pick=""
    [ -z "$pick" ] && pick=$default
    case "$pick" in
        ''|*[!0-9]*) printf '%s\n' "$default" ;;
        *)
            if [ "$pick" -ge 1 ] && [ "$pick" -lt "$i" ]; then
                eval "printf '%s\\n' \"\${$pick}\""
            else
                printf '%s\n' "$default"
            fi
            ;;
    esac
}

# ---------------------------------------------------------------------------
# persistent plan (defaults)
# ---------------------------------------------------------------------------
KEYBOARD=us
TIMEZONE=UTC
NETWORK_NOTE="not configured"
INSTALL_TYPE=erase
TARGET=""
FILESYSTEM=btrfs
SWAP=0
ENCRYPT=no
ENCRYPTION_PASS=""
ROOT_PASS=rstl
HOSTNAME=rstl
USERNAME=rustle
USER_PASS=rstl
AUTOLOGIN=yes
BOOTLOADER=grub
INIT=systemd
SHOW_PASSWORDS=no
ADVANCED=no
KERNEL_SET=cachyos
W_CHANGES=RAM2
BROWSER=none
EXTRAS="rstl-pick bluetooth pipewire"

# ---------------------------------------------------------------------------
# screens
# ---------------------------------------------------------------------------
screen_welcome() {
    clear_screen
    printf 'rstl.sway installer\n'
    hr
    printf 'step 1 of 8: welcome\n\n'
    KEYBOARD=$(ask_choice 'keyboard layout' "$KEYBOARD" us uk de fr es it jp br pl ru se fi nl ch)
    TIMEZONE=$(ask 'timezone (Region/City)' "$TIMEZONE")
    if [ ! -f "/usr/share/zoneinfo/$TIMEZONE" ]; then
        printf 'unknown timezone, keeping UTC\n'
        TIMEZONE=UTC
    fi
}

screen_network() {
    clear_screen
    printf 'rstl.sway installer\n'
    hr
    printf 'step 2 of 8: network\n\n'
    if command -v nmcli >/dev/null 2>&1; then
        nmcli -t -f DEVICE,TYPE,STATE,CONNECTION dev status | sed 's/:/  /g'
    fi
    printf '\n'
    printf 'configure Wi-Fi with nmtui before installing if you need network\n'
    choice=$(ask_choice 'use network setup?' 'continue' 'continue' 'open nmtui')
    if [ "$choice" = 'open nmtui' ] && command -v nmtui >/dev/null 2>&1; then
        nmtui
        NETWORK_NOTE="configured via nmtui"
    elif nmcli -t -f STATE dev status 2>/dev/null | grep -q '^connected'; then
        NETWORK_NOTE="connected"
    fi
}

list_disks() {
    for d in /sys/block/*; do
        name=${d##*/}
        case "$name" in loop*|ram*|zram*) continue ;; esac
        sectors=$(cat "$d/size" 2>/dev/null || echo 0)
        gib=$((sectors * 512 / 1024 / 1024 / 1024))
        printf '/dev/%s  (~%s GiB)\n' "$name" "$gib"
    done
}

screen_storage() {
    clear_screen
    printf 'rstl.sway installer\n'
    hr
    printf 'step 3 of 8: storage\n\n'
    option_list=$(list_disks)
    targets=""
    for line in $option_list; do
        dev=${line%% *}
        targets="$targets $dev"
    done
    set -- $targets
    if [ "$#" -eq 0 ]; then
        printf 'no writable disks found\n'
        return
    fi
    [ -z "$TARGET" ] && TARGET=$1
    printf 'available disks:\n%s\n\n' "$option_list"
    INSTALL_TYPE=$(ask_choice 'installation type' "$INSTALL_TYPE" erase alongside manual)
    TARGET=$(ask_choice 'target disk' "$TARGET" "$@")
    FILESYSTEM=$(ask_choice 'filesystem' "$FILESYSTEM" btrfs ext4 xfs)
    SWAP=$(ask 'swap size (MiB, 0 = none)' "$SWAP")
}

show_pass() { # stored value
    if [ "$SHOW_PASSWORDS" = yes ]; then
        printf '%s' "$1"
    else
        n=$(printf '%s' "$1" | wc -c)
        i=1
        while [ "$i" -lt "$n" ]; do printf '*'; i=$((i + 1)); done
    fi
}

screen_security() {
    clear_screen
    printf 'rstl.sway installer\n'
    hr
    printf 'step 4 of 8: security\n\n'
    ENCRYPT=$(ask_choice 'encrypt target partition' "$ENCRYPT" no yes)
    if [ "$ENCRYPT" = yes ]; then
        ENCRYPTION_PASS=$(ask_secret 'encryption passphrase')
        confirm=$(ask_secret 'confirm encryption passphrase')
        if [ "$ENCRYPTION_PASS" != "$confirm" ] || [ -z "$ENCRYPTION_PASS" ]; then
            printf 'passphrases empty or do not match, encryption left off\n'
            ENCRYPT=no
            ENCRYPTION_PASS=""
        fi
    fi
    printf 'root password currently: %s\n' "$(show_pass "$ROOT_PASS")"
    ROOT_PASS=$(ask_secret 'root password')
    confirm=$(ask_secret 'confirm root password')
    if [ "$ROOT_PASS" != "$confirm" ]; then
        printf 'passwords do not match, please try again\n'
        screen_security
        return
    fi
}

screen_identity() {
    clear_screen
    printf 'rstl.sway installer\n'
    hr
    printf 'step 5 of 8: identity\n\n'
    HOSTNAME=$(ask 'hostname' "$HOSTNAME")
    USERNAME=$(ask 'username' "$USERNAME")
    printf 'user password currently: %s\n' "$(show_pass "$USER_PASS")"
    USER_PASS=$(ask_secret 'user password')
    confirm=$(ask_secret 'confirm user password')
    if [ "$USER_PASS" != "$confirm" ]; then
        printf 'passwords do not match, please try again\n'
        screen_identity
        return
    fi
    AUTOLOGIN=$(ask_choice 'automatic login into sway' "$AUTOLOGIN" yes no)
}

screen_system() {
    clear_screen
    printf 'rstl.sway installer\n'
    hr
    printf 'step 6 of 8: system\n\n'
    BOOTLOADER=$(ask_choice 'bootloader' "$BOOTLOADER" grub)
    INIT=$(ask_choice 'init system' "$INIT" systemd runit)
    SHOW_PASSWORDS=$(ask_choice 'show passwords in later steps' "$SHOW_PASSWORDS" no yes)
    ADVANCED=$(ask_choice 'advanced frugal configuration?' "$ADVANCED" no yes)
    if [ "$ADVANCED" = yes ]; then
        KERNEL_SET=$(ask_choice 'kernel set' "$KERNEL_SET" cachyos rstl vdpup)
        W_CHANGES=$(ask_choice 'changes mode' "$W_CHANGES" RAM2 RAM1 media)
    fi
}

screen_software() {
    clear_screen
    printf 'rstl.sway installer\n'
    hr
    printf 'step 7 of 8: software\n\n'
    BROWSER=$(ask_choice 'browser' "$BROWSER" none firefox)
    printf 'optional components (space separated):\n'
    EXTRAS=$(ask 'extras' "$EXTRAS")
}

plan_summary() {
    printf 'language:      en_US.UTF-8\n'
    printf 'keyboard:      %s\n' "$KEYBOARD"
    printf 'timezone:      %s\n' "$TIMEZONE"
    printf 'network:       %s\n' "$NETWORK_NOTE"
    printf 'install type:  %s\n' "$INSTALL_TYPE"
    printf 'target:        %s\n' "$TARGET"
    printf 'filesystem:    %s\n' "$FILESYSTEM"
    printf 'swap:          %s MiB\n' "$SWAP"
    printf 'encryption:    %s\n' "$ENCRYPT"
    printf 'hostname:      %s\n' "$HOSTNAME"
    printf 'user:          %s\n' "$USERNAME"
    printf 'autologin:     %s\n' "$AUTOLOGIN"
    printf 'bootloader:    %s\n' "$BOOTLOADER"
    printf 'init:          %s\n' "$INIT"
    printf 'browser:       %s\n' "$BROWSER"
    printf 'extras:        %s\n' "$EXTRAS"
    if [ "$ADVANCED" = yes ]; then
        printf 'kernel set:    %s\n' "$KERNEL_SET"
        printf 'w_changes:     %s\n' "$W_CHANGES"
    fi
}

screen_review() {
    clear_screen
    printf 'rstl.sway installer\n'
    hr
    printf 'step 8 of 8: review\n\n'
    plan_summary
    printf '\n'
    ask_choice 'proceed with installation?' 'no' 'no' 'yes'
}

# ---------------------------------------------------------------------------
# frugal install backend
# ---------------------------------------------------------------------------
find_frugal() {
    for candidate in "$1"/*; do
        [ -d "$candidate" ] || continue
        [ -f "$candidate/vmlinuz" ] && [ -f "$candidate/initrd.gz" ] || continue
        printf '%s\n' "$candidate"
        return 0
    done
    return 1
}

force_symlink() { # src dst
    rm -f "$2" 2>/dev/null || true
    ln -s "$1" "$2"
}

do_install() {
    clear_screen
    printf 'installing rstl.sway\n'
    hr
    source=$(find_frugal /mnt/iso) || {
        printf 'could not find the live frugal under /mnt/iso\n'
        return 1
    }
    target_mount=/mnt/target
    mkdir -p "$target_mount/FRUGALS/BOOT/kernels" \
             "$target_mount/FRUGALS/BOOT/modules" \
             "$target_mount/FRUGALS/BOOT/firmware" \
             "$target_mount/FRUGALS/rstl.sway" \
             "$target_mount/FRUGALS/rescue.rstl" || return 1

    if [ -n "$TARGET" ] && ! mountpoint -q "$target_mount" 2>/dev/null; then
        mount "$TARGET" "$target_mount" || return 1
    fi

    frugals="$target_mount/FRUGALS"
    boot="$frugals/BOOT"
    inst="$frugals/rstl.sway"
    rescue="$frugals/rescue.rstl"

    printf 'copying kernel, initrd, modules and firmware\n'
    cp -a "$source/vmlinuz" "$boot/kernels/vmlinuz-rstl"
    cp -a "$source/initrd.gz" "$inst/initrd.gz"
    [ -f "$source/00modules.sfs" ] && cp -a "$source/00modules.sfs" "$boot/modules/00modules-rstl.sfs"
    [ -f "$source/01firmware.sfs" ] && cp -a "$source/01firmware.sfs" "$boot/firmware/01firmware-rstl.sfs"

    printf 'decompressing 07rootfs.sfs into %s/07rootfs\n' "$inst"
    if [ -f "$source/07rootfs.sfs" ]; then
        unsquashfs -f -d "$inst/07rootfs" "$source/07rootfs.sfs" || return 1
    fi

    printf 'linking BOOT resources into installed frugal and rescue\n'
    force_symlink "$boot/kernels/vmlinuz-rstl" "$inst/vmlinuz"
    force_symlink "$boot/modules/00modules-rstl.sfs" "$inst/00modules.sfs"
    force_symlink "$boot/firmware/01firmware-rstl.sfs" "$inst/01firmware.sfs"
    force_symlink "$boot/kernels/vmlinuz-rstl" "$rescue/vmlinuz"
    force_symlink "$inst/initrd.gz" "$rescue/initrd.gz"
    force_symlink "$boot/modules/00modules-rstl.sfs" "$rescue/00modules.sfs"
    force_symlink "$boot/firmware/01firmware-rstl.sfs" "$rescue/01firmware.sfs"
    force_symlink "$inst/07rootfs" "$rescue/07rootfs"

    uuid=$(blkid -s UUID -o value "$TARGET" 2>/dev/null)
    [ -z "$uuid" ] && uuid=YOUR-UUID-HERE
    cat > "$frugals/grub_config.txt" <<EOF
menuentry "rstl.sway" {
    search --no-floppy --fs-uuid --set=root $uuid
    linux   /FRUGALS/rstl.sway/vmlinuz w_bootfrom=UUID=$uuid=/FRUGALS/rstl.sway w_changes=$W_CHANGES logo.nologo
    initrd  /FRUGALS/rstl.sway/initrd.gz
}
menuentry "rstl.sway (rescue)" {
    search --no-floppy --fs-uuid --set=root $uuid
    linux   /FRUGALS/rescue.rstl/vmlinuz w_bootfrom=UUID=$uuid=/FRUGALS/rescue.rstl w_changes=RAM2 logo.nologo
    initrd  /FRUGALS/rescue.rstl/initrd.gz
}
EOF
    mkdir -p /etc/grub.d
    cp "$frugals/grub_config.txt" /etc/grub.d/40_rstl_custom
    grub-install "$TARGET" 2>/dev/null || true
    grub-mkconfig -o /boot/grub/grub.cfg 2>/dev/null || true

    printf '%s\n' "$HOSTNAME" > "$inst/07rootfs/etc/hostname" 2>/dev/null || true
    printf 'LANG=en_US.UTF-8\n' > "$inst/07rootfs/etc/locale.conf" 2>/dev/null || true
    printf 'KEYMAP=%s\n' "$KEYBOARD" > "$inst/07rootfs/etc/vconsole.conf" 2>/dev/null || true
    rm -f "$inst/07rootfs/etc/localtime" 2>/dev/null || true
    ln -s "/usr/share/zoneinfo/$TIMEZONE" "$inst/07rootfs/etc/localtime" 2>/dev/null || true

    printf '\ninstallation complete under %s\n' "$frugals"
    printf 'reboot and select rstl.sway from GRUB\n'
}

# ---------------------------------------------------------------------------
# main menu + wizard loop
# ---------------------------------------------------------------------------
main_menu() {
    clear_screen
    printf 'rstl.sway\n'
    printf 'minimal arch experience\n'
    hr
    printf '  1) install rstl.sway\n'
    printf '  2) try live desktop\n'
    printf '  3) network setup\n'
    printf '  4) shell\n'
    printf '  5) reboot\n'
    printf '  6) power off\n'
    printf '  7) quit\n'
    printf '\n'
    printf 'select [1]: '
    IFS= read -r choice || choice=1
    case "${choice:-1}" in
        1) wizard ;;
        2) sway ;;
        3) nmtui ;;
        4) ${SHELL:-/bin/sh} ;;
        5) reboot ;;
        6) poweroff ;;
        7|*) exit 0 ;;
    esac
}

wizard() {
    step=1
    while [ "$step" -ge 1 ] && [ "$step" -le 8 ]; do
        case "$step" in
            1) screen_welcome ;;
            2) screen_network ;;
            3) screen_storage ;;
            4) screen_security ;;
            5) screen_identity ;;
            6) screen_system ;;
            7) screen_software ;;
            8)
                answer=$(screen_review)
                if [ "$answer" = yes ]; then
                    do_install
                    return
                fi
                step=7
                continue
                ;;
        esac
        printf '\n'
        next=$(ask_choice 'next action' 'next' 'next' 'back' 'main menu')
        case "$next" in
            back) step=$((step - 1)) ;;
            'main menu') return ;;
            *) step=$((step + 1)) ;;
        esac
    done
}

while true; do
    main_menu
done

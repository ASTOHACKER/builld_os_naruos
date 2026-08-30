#!/usr/bin/env bash
# =============================================================================
# AethelOS ISO Builder — build_os.sh
# =============================================================================
# A single, self-contained Bash script that runs on an Arch Linux host (as root)
# and, using upstream `archiso`, compiles a bootable **AethelOS** ISO:
# a developer-centric, Wayland-first distribution with macOS/Windows-flavoured
# aesthetics built on Hyprland, Waybar, Rofi, Kitty, Fish + Starship, and a full
# dev toolchain.
#
# Usage:  sudo bash build_os.sh
# Output: ./out/aethelos-<YYYY.MM.DD>-x86_64.iso
#
# All packages come from the Arch `extra` repository — no AUR, fully reproducible.
# =============================================================================
set -euo pipefail

# ---------------------------------------------------------------------------
# Configuration variables
# ---------------------------------------------------------------------------
OS_NAME="AethelOS"
OS_ID="aethelos"
OS_HOSTNAME="aethelos"
DEV_USER="developer"
DEV_UID=1000
DEV_GID=1000

# Directories (override via environment if desired)
PROFILE_DIR="${PROFILE_DIR:-$(pwd)/aethelos}"
WORK_DIR="${WORK_DIR:-$(pwd)/work}"
OUT_DIR="${OUT_DIR:-$(pwd)/out}"

# releng source (shipped by the `archiso` package)
RELENG="/usr/share/archiso/configs/releng"

# ---------------------------------------------------------------------------
# Helper functions
# ---------------------------------------------------------------------------
log() { printf '\033[1;34m[*]\033[0m %s\n' "$*" >&2; }
err() { printf '\033[1;31m[!]\033[0m %s\n' "$*" >&2; }

# ---------------------------------------------------------------------------
# Step 1 — Pre-flight checks
# ---------------------------------------------------------------------------
log "Running pre-flight checks…"

# Must be root (mkarchiso requires root for chroot, mount, etc.)
if [[ $EUID -ne 0 ]]; then
    err "This script must be run as root.  Try:  sudo bash $0"
    exit 1
fi

# Must be an Arch Linux host
if ! command -v pacman >/dev/null 2>&1; then
    err "pacman not found — this script must run on an Arch Linux host."
    exit 1
fi

# ---------------------------------------------------------------------------
# Step 2 — Install host build prerequisites
# ---------------------------------------------------------------------------
log "Installing host prerequisites (archiso, git, base-devel, qemu-desktop)…"
pacman -Sy --needed --noconfirm archiso git base-devel qemu-desktop

# Verify releng is now available
if [[ ! -d "$RELENG" ]]; then
    err "releng profile still missing at $RELENG after installing archiso."
    err "Cannot continue."
    exit 1
fi
log "Prerequisites OK."

# ---------------------------------------------------------------------------
# Step 3 — Create clean profile from releng
# ---------------------------------------------------------------------------
log "Creating clean AethelOS profile from releng…"
rm -rf "$PROFILE_DIR"
cp -r "$RELENG" "$PROFILE_DIR"
log "Profile directory: $PROFILE_DIR"

# ---------------------------------------------------------------------------
# Step 4 — Append package list to packages.x86_64
# ---------------------------------------------------------------------------
# releng already ships: base, linux, linux-firmware, mkinitcpio,
# mkinitcpio-archiso, sudo, vim, tmux, zsh, openssh, wpa_supplicant,
# intel-ucode, amd-ucode, reflector, less, nano, etc.
# We APPEND our packages (pacman de-dupes automatically).
# ---------------------------------------------------------------------------
log "Appending AethelOS package list to packages.x86_64…"
cat >> "$PROFILE_DIR/packages.x86_64" <<'PKGS'

# =============================================================================
# AethelOS — Hyprland / Wayland desktop
# =============================================================================
hyprland
uwsm
xdg-desktop-portal
xdg-desktop-portal-hyprland
xdg-desktop-portal-gtk
polkit-gnome
qt5-wayland
qt6-wayland
waybar
rofi
swaybg
mako
kitty
greetd
greetd-tuigreet
wl-clipboard
cliphist
grim
slurp
brightnessctl
pavucontrol

# =============================================================================
# AethelOS — Shell & developer toolchain
# =============================================================================
fish
starship
neovim
git
base-devel
docker
docker-compose
nodejs
npm
python
python-pip
gcc
make

# =============================================================================
# AethelOS — Fonts
# =============================================================================
ttf-jetbrains-mono-nerd
noto-fonts
noto-fonts-emoji

# =============================================================================
# AethelOS — File manager, network, audio, extras
# =============================================================================
nautilus
networkmanager
network-manager-applet
pipewire
pipewire-pulse
pipewire-alsa
wireplumber
htop
fd
ripgrep
fzf
PKGS
log "Package list appended."

# ---------------------------------------------------------------------------
# Step 5 — Generate skel configuration files
# ---------------------------------------------------------------------------
# All dotfiles are written to airootfs/etc/skel/.config/... and then mirrored
# into airootfs/home/developer/ (the live user's home).  Ownership is fixed
# via file_permissions in profiledef.sh (trailing / = recursive).
# ---------------------------------------------------------------------------
log "Generating skel configuration files…"
SKEL="$PROFILE_DIR/airootfs/etc/skel"

# ---- 5a. Hyprland --------------------------------------------------------
mkdir -p "$SKEL/.config/hypr"
cat <<'HYPR' > "$SKEL/.config/hypr/hyprland.conf"
# AethelOS — Hyprland configuration

# Monitor — auto-detect preferred resolution, scale 1
monitor=,preferred,auto,1

# Environment
env = XDG_SESSION_TYPE,wayland
env = XDG_CURRENT_DESKTOP,Hyprland
env = XDG_SESSION_DESKTOP,Hyprland
env = QT_QPA_PLATFORM,wayland
env = QT_WAYLAND_DISABLE_WINDOWDECORATION,1
env = GDK_BACKEND,wayland
env = SDL_VIDEODRIVER,wayland
env = QT_AUTO_SCREEN_SCALE_FACTOR,1
env = MOZ_ENABLE_WAYLAND,1
env = XCURSOR_SIZE,24

# Autostart (run once)
exec-once = dbus-update-activation-environment --all
exec-once = systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP
exec-once = waybar
exec-once = swaybg -c '#1a1b26' -m fill_color
exec-once = mako
exec-once = /usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1
exec-once = nm-applet --indicator
exec-once = wl-paste -t text --watch cliphist store

# Input
input {
    kb_layout = us
    follow_mouse = 1
    touchpad {
        tap-to-click = 1
        natural_scroll = 1
    }
    sensitivity = 0
}

# General — gaps, borders, colours
general {
    gaps_in = 5
    gaps_out = 10
    border_size = 2
    col.active_border = rgba(c0caf5aa)
    col.inactive_border = rgba(414868aa)
    layout = dwindle
}

# Decoration — blur, shadows, rounding
decoration {
    rounding = 10
    blur {
        enabled = true
        size = 8
        passes = 2
        new_optimizations = true
    }
    drop_shadow = true
    shadow_range = 15
    shadow_render_power = 3
    col.shadow = rgba(1a1b26ee)
}

# Animations — smooth bezier curves
animations {
    enabled = true
    bezier = smooth, 0.25, 1, 0.5, 1
    animation = windows, 1, 5, smooth, slide
    animation = windowsOut, 1, 5, smooth, slide
    animation = border, 1, 8, smooth
    animation = fade, 1, 5, smooth
    animation = workspaces, 1, 4, smooth, slide
}

# Layer rules — acrylic blur for bar, launcher, notifications
layerrule = blur,waybar
layerrule = blur,rofi
layerrule = blur,mako
layerrule = ignorezero,waybar

# Dwindle layout
dwindle {
    pseudotile = false
    preserve_split = true
    smart_resizing = true
}

# Key bindings (Super = Win/Cmd)
$mod = SUPER

# Launchers
bind = $mod, Return, exec, kitty
bind = $mod, Q, exec, kitty
bind = $mod, Space, exec, rofi -show drun
bind = $mod, E, exec, nautilus
bind = $mod, V, exec, cliphist list | rofi -dmenu | cliphist decode | wl-copy

# Window management
bind = $mod Shift, Q, killactive,
bind = $mod, M, exit,
bind = $mod, F, fullscreen,
bind = $mod, T, togglefloating,

# Focus
bind = $mod, left, movefocus, l
bind = $mod, right, movefocus, r
bind = $mod, up, movefocus, u
bind = $mod, down, movefocus, d

# Workspaces 1-10
bind = $mod, 1, workspace, 1
bind = $mod, 2, workspace, 2
bind = $mod, 3, workspace, 3
bind = $mod, 4, workspace, 4
bind = $mod, 5, workspace, 5
bind = $mod, 6, workspace, 6
bind = $mod, 7, workspace, 7
bind = $mod, 8, workspace, 8
bind = $mod, 9, workspace, 9
bind = $mod, 0, workspace, 10

# Move window to workspace
bind = $mod Shift, 1, movetoworkspace, 1
bind = $mod Shift, 2, movetoworkspace, 2
bind = $mod Shift, 3, movetoworkspace, 3
bind = $mod Shift, 4, movetoworkspace, 4
bind = $mod Shift, 5, movetoworkspace, 5
bind = $mod Shift, 6, movetoworkspace, 6
bind = $mod Shift, 7, movetoworkspace, 7
bind = $mod Shift, 8, movetoworkspace, 8
bind = $mod Shift, 9, movetoworkspace, 9
bind = $mod Shift, 0, movetoworkspace, 10

# Scroll through workspaces
bind = $mod, mouse_down, workspace, e+1
bind = $mod, mouse_up, workspace, e-1

# Mouse bindings
bindm = $mod, mouse:272, movewindow
bindm = $mod, mouse:273, resizewindow

# Window rules
windowrule = float, ^(pavucontrol)$
windowrule = float, ^(polkit-gnome-authentication-agent-1)$
windowrule = float, ^(nm-connection-editor)$
windowrule = opacity 0.95 0.90, class:.*
HYPR

# ---- 5b. Waybar — config (JSON) -------------------------------------------
mkdir -p "$SKEL/.config/waybar"
cat <<'WBCFG' > "$SKEL/.config/waybar/config"
{
    "layer": "top",
    "position": "top",
    "height": 38,
    "spacing": 4,
    "margin": 8,
    "modules-left": ["hyprland/workspaces", "hyprland/window"],
    "modules-center": ["clock"],
    "modules-right": ["cpu", "memory", "temperature", "network", "pulseaudio", "tray"],
    "hyprland/workspaces": {
        "format": "{icon}",
        "on-click": "activate",
        "format-icons": {
            "1": "1",
            "2": "2",
            "3": "3",
            "4": "4",
            "5": "5",
            "6": "6",
            "7": "7",
            "8": "8",
            "9": "9",
            "10": "10",
            "default": " "
        }
    },
    "hyprland/window": {
        "format": "{}",
        "max_length": 50
    },
    "clock": {
        "format": " {:%H:%M  %a %d %b}",
        "tooltip-format": "<tt><small>{calendar}</small></tt>"
    },
    "cpu": {
        "format": " {usage}%",
        "tooltip": false
    },
    "memory": {
        "format": " {}%"
    },
    "temperature": {
        "thermal-zone": 2,
        "hwmon-path": "/sys/class/hwmon/hwmon2/temp1_input",
        "critical-threshold": 80,
        "format": "{temperatureC}C"
    },
    "network": {
        "format-wifi": " {essid} ({signalStrength}%)",
        "format-ethernet": " {ipaddr}",
        "format-disconnected": " Disconnected"
    },
    "pulseaudio": {
        "format": " {volume}%",
        "format-muted": " {volume}%",
        "on-click": "pavucontrol"
    },
    "tray": {
        "spacing": 8
    }
}
WBCFG

# ---- 5c. Waybar — style.css -----------------------------------------------
cat <<'WBCSS' > "$SKEL/.config/waybar/style.css"
/* AethelOS — Waybar acrylic dark theme (Tokyo Night inspired) */

* {
    border: none;
    border-radius: 0;
    font-family: "JetBrainsMono Nerd Font", monospace;
    font-size: 13px;
    min-height: 0;
}

window#waybar {
    background: rgba(26, 27, 38, 0.65);
    color: #c0caf5;
}

#workspaces {
    background: rgba(65, 72, 104, 0.4);
    margin: 4px 4px 4px 8px;
    border-radius: 10px;
    padding: 0 6px;
}

#workspaces button {
    color: #565f89;
    padding: 0 8px;
    border-radius: 8px;
    margin: 2px;
}

#workspaces button.active {
    color: #c0caf5;
    background: rgba(122, 162, 247, 0.25);
}

#workspaces button:hover {
    background: rgba(122, 162, 247, 0.15);
    color: #7aa2f7;
}

#window {
    background: rgba(65, 72, 104, 0.4);
    margin: 4px;
    border-radius: 10px;
    padding: 0 12px;
    color: #a9b1d6;
}

#clock {
    background: rgba(122, 162, 247, 0.15);
    color: #7aa2f7;
    margin: 4px;
    border-radius: 10px;
    padding: 0 16px;
    font-weight: bold;
}

#cpu, #memory, #temperature {
    background: rgba(65, 72, 104, 0.4);
    margin: 4px 2px;
    border-radius: 10px;
    padding: 0 10px;
    color: #9ece6a;
}

#network {
    background: rgba(65, 72, 104, 0.4);
    margin: 4px 2px;
    border-radius: 10px;
    padding: 0 10px;
    color: #bb9af7;
}

#pulseaudio {
    background: rgba(65, 72, 104, 0.4);
    margin: 4px 2px;
    border-radius: 10px;
    padding: 0 10px;
    color: #e0af68;
}

#tray {
    background: rgba(65, 72, 104, 0.4);
    margin: 4px 8px 4px 2px;
    border-radius: 10px;
    padding: 0 10px;
}
WBCSS

# ---- 5d. Kitty terminal ---------------------------------------------------
mkdir -p "$SKEL/.config/kitty"
cat <<'KITTY' > "$SKEL/.config/kitty/kitty.conf"
# AethelOS — Kitty terminal configuration

# Font
font_family      JetBrainsMono Nerd Font
bold_font        auto
italic_font      auto
bold_italic_font auto
font_size        12.0

# Shell
shell fish

# Tokyo Night inspired palette
foreground              #c0caf5
background              #1a1b26
selection_foreground    #1a1b26
selection_background    #33467c
cursor                  #7aa2f7
cursor_text_color       #1a1b26

# Black
color0   #15161e
color8   #414868
# Red
color1   #f7768e
color9   #f7768e
# Green
color2   #9ece6a
color10  #9ece6a
# Yellow
color3   #e0af68
color11  #e0af68
# Blue
color4   #7aa2f7
color12  #7aa2f7
# Magenta
color5   #bb9af7
color13  #bb9af7
# Cyan
color6   #7dcfff
color14  #7dcfff
# White
color7   #a9b1d6
color15  #c0caf5

# Window
background_opacity      0.92
window_padding_width    8 8
cursor_shape            beam
cursor_blink_interval   0.5

# Scrolling
scrollback_lines        10000

# Misc
copy_on_select          yes
enable_kitty_graphics   no
strip_trailing_spaces   always
tab_bar_edge            top
tab_bar_style           powerline
KITTY

# ---- 5e. Fish shell -------------------------------------------------------
mkdir -p "$SKEL/.config/fish"
cat <<'FISH' > "$SKEL/.config/fish/config.fish"
# AethelOS — Fish shell configuration

# Suppress greeting
set -U fish_greeting ""

# Starship prompt
starship init fish | source

# Environment variables
set -gx EDITOR nvim
set -gx VISUAL nvim

# Aliases
alias ll='ls -lah'
alias gs='git status'
alias gd='git diff'
alias v='nvim'

# fzf integration (guarded — fzf may not be installed yet)
if type -q fzf
    fzf --fish | source
end
FISH

# ---- 5f. Starship prompt ---------------------------------------------------
cat <<'STAR' > "$SKEL/.config/starship.toml"
# AethelOS — Starship prompt (Tokyo Night palette)

add_newline = false
palette = "tokyo-night"

[palettes.tokyo-night]
blue = "#7aa2f7"
cyan = "#7dcfff"
green = "#9ece6a"
purple = "#bb9af7"
red = "#f7768e"
yellow = "#e0af68"
fg = "#c0caf5"
dim = "#565f89"

[directory]
style = "bold cyan"
truncation_length = 3
truncate_to_repo = true

[git_branch]
symbol = " "
style = "purple"

[git_status]
style = "yellow"

[nodejs]
symbol = " "
style = "green"

[python]
symbol = " "
style = "yellow"

[rust]
symbol = " "
style = "red"

[character]
success_symbol = "[->](bold green)"
error_symbol = "[->](bold red)"

[line_break]
disabled = false
STAR

# ---- 5g. Rofi launcher ----------------------------------------------------
mkdir -p "$SKEL/.config/rofi"
cat <<'ROFI' > "$SKEL/.config/rofi/config.rasi"
/* AethelOS — Rofi dark launcher configuration */

configuration {
    modi: "drun,run,window";
    show-icons: true;
    matching: "fuzzy";
    font: "JetBrainsMono Nerd Font 12";
    icon-theme: "Adwaita";
    drun-display-format: "{name}";
}

@theme "/dev/null"

window {
    background-color: rgba(26, 27, 38, 0.92);
    border: 2px solid;
    border-color: #7aa2f7;
    border-radius: 12px;
    width: 500px;
    padding: 16px;
}

entry {
    placeholder: "Search…";
    text-color: #c0caf5;
    padding: 8px 12px;
    border-radius: 8px;
    background-color: rgba(65, 72, 104, 0.4);
}

listview {
    lines: 8;
    columns: 1;
    scrollbar: false;
    padding: 8px 0 0;
}

element {
    padding: 8px 12px;
    border-radius: 8px;
    spacing: 10px;
}

element-icon {
    size: 24px;
}

element-text {
    text-color: #a9b1d6;
}

element selected {
    background-color: rgba(122, 162, 247, 0.2);
    text-color: #c0caf5;
}

element selected.urgent {
    background-color: rgba(247, 118, 142, 0.2);
}
ROFI

# ---- 5h. Mako notifications ------------------------------------------------
mkdir -p "$SKEL/.config/mako"
cat <<'MAKO' > "$SKEL/.config/mako/config"
# AethelOS — Mako notification daemon (Wayland layer-shell)

font=JetBrainsMono Nerd Font 11
background-color=#1a1b26
text-color=#c0caf5
border-size=2
border-color=#7aa2f7
border-radius=10
padding=10
margin=12
default-timeout=5000
anchor=top-right
MAKO

# ---- 5i. Mirror skel -> home/developer -------------------------------------
log "Mirroring skel into home/developer…"
mkdir -p "$PROFILE_DIR/airootfs/home"
rm -rf "$PROFILE_DIR/airootfs/home/developer"
cp -aT "$SKEL" "$PROFILE_DIR/airootfs/home/developer"

# ---- 5j. PipeWire user service symlinks (for developer) -------------------
log "Creating PipeWire user service symlinks…"
PW_USER="$PROFILE_DIR/airootfs/home/developer/.config/systemd/user"
mkdir -p "$PW_USER/default.target.wants" "$PW_USER/sockets.target.wants"
ln -sf /usr/lib/systemd/user/wireplumber.service      "$PW_USER/default.target.wants/wireplumber.service"
ln -sf /usr/lib/systemd/user/pipewire.service          "$PW_USER/default.target.wants/pipewire.service"
ln -sf /usr/lib/systemd/user/pipewire.socket           "$PW_USER/sockets.target.wants/pipewire.socket"
ln -sf /usr/lib/systemd/user/pipewire-pulse.socket     "$PW_USER/sockets.target.wants/pipewire-pulse.socket"

log "Skel configuration complete."

# ---------------------------------------------------------------------------
# Step 6 — System identity, accounts, hooks, services, profiledef
# ---------------------------------------------------------------------------
log "Configuring system identity, accounts, and services…"
AIROOT="$PROFILE_DIR/airootfs"

# ---- 6a. /etc/os-release (unowned file — survives pacstrap) ---------------
cat <<'OSR' > "$AIROOT/etc/os-release"
NAME="AethelOS"
ID=aethelos
ID_LIKE=arch
PRETTY_NAME="AethelOS"
VERSION="1.0"
VERSION_ID=1.0
ANSI_COLOR="0;36"
BUILD_ID="rolling"
HOME_URL="https://aethelos.example"
SUPPORT_URL="https://aethelos.example"
BUG_REPORT_URL="https://aethelos.example"
OSR

# ---- 6b. hostname ---------------------------------------------------------
echo "$OS_HOSTNAME" > "$AIROOT/etc/hostname"

# ---- 6c. locale.conf ------------------------------------------------------
cat <<'LOC' > "$AIROOT/etc/locale.conf"
LANG=C.UTF-8
LOC

# ---- 6d. passwd (overwrite releng's) --------------------------------------
cat <<PWD > "$AIROOT/etc/passwd"
root:x:0:0:root:/root:/usr/bin/zsh
${DEV_USER}:x:${DEV_UID}:${DEV_GID}::/home/${DEV_USER}:/usr/bin/fish
PWD

# ---- 6e. shadow (overwrite; empty passwords = passwordless live login) ---
cat <<SHD > "$AIROOT/etc/shadow"
root::14871::::::
${DEV_USER}::14871::::::
SHD

# ---- 6f. sudoers.d/10-developer (NOPASSWD sudo for live user) -------------
mkdir -p "$AIROOT/etc/sudoers.d"
cat <<SUDO > "$AIROOT/etc/sudoers.d/10-developer"
${DEV_USER} ALL=(ALL) NOPASSWD: ALL
SUDO

# ---- 6g. greetd config.toml (auto-login to Hyprland via uwsm) ------------
mkdir -p "$AIROOT/etc/greetd"
cat <<'GREETD' > "$AIROOT/etc/greetd/config.toml"
[terminal]
vt = 1

[default_session]
command = "tuigreet --cmd start-hyprland --time --remember --asterisks"
user = "greeter"

[initial_session]
command = "uwsm start -- hyprland.desktop"
user = "developer"
GREETD

# ---- 6h. start-hyprland helper script -------------------------------------
mkdir -p "$AIROOT/usr/local/bin"
cat <<'STARTHYPR' > "$AIROOT/usr/local/bin/start-hyprland"
#!/bin/sh
# AethelOS — launch Hyprland via uwsm (called by tuigreet after logout)
exec uwsm start -- hyprland.desktop
STARTHYPR
chmod +x "$AIROOT/usr/local/bin/start-hyprland"

# ---- 6i. User-groups alpm hook (build-time group membership) --------------
mkdir -p "$AIROOT/etc/pacman.d/hooks"
cat <<'HOOK' > "$AIROOT/etc/pacman.d/hooks/95-aethelos-user-groups.hook"
# AethelOS — Add developer to standard groups (idempotent, tolerant)
# TriggeredBy fires when filesystem, docker, or systemd are installed.
# HookDir is forced by archiso so this runs during the build pacstrap.
[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = filesystem
Target = docker
Target = systemd

[Action]
Description = AethelOS: configure developer user groups
When = PostTransaction
Exec = /bin/sh -c 'if id developer 2>/dev/null; then getent group developer >/dev/null || groupadd -g 1000 developer; for g in wheel docker video audio input storage optical network power rfkill users; do getent group "$g" >/dev/null && gpasswd -a developer "$g" 2>/dev/null || true; done; fi'
HOOK

# ---- 6j. NoUpgrade in profile pacman.conf --------------------------------
# Protect overlay files from being overwritten by package installation
# during pacstrap (overlay is applied BEFORE pacstrap).
log "Setting NoUpgrade in profile pacman.conf…"
# Remove any existing NoUpgrade lines (commented or not)
sed -i '/^[#[:space:]]*NoUpgrade/d' "$PROFILE_DIR/pacman.conf"
# Insert after [options]
sed -i '/^\[options\]/a NoUpgrade = etc/passwd etc/shadow etc/hostname etc/locale.conf etc/os-release etc/greetd/config.toml etc/sudoers etc/sudoers.d/10-developer' "$PROFILE_DIR/pacman.conf"

# ---- 6k. Service symlinks -------------------------------------------------
log "Configuring systemd service symlinks…"
SYS="$AIROOT/etc/systemd/system"

# Create target directories (idempotent)
mkdir -p "$SYS/graphical.target.wants" "$SYS/multi-user.target.wants" "$SYS/sockets.target.wants"

# Default target -> graphical (boots to display manager)
ln -sfn /usr/lib/systemd/system/graphical.target "$SYS/default.target"

# greetd (display manager / auto-login)
ln -sf /usr/lib/systemd/system/greetd.service "$SYS/graphical.target.wants/greetd.service"

# NetworkManager (replaces systemd-networkd)
ln -sf /usr/lib/systemd/system/NetworkManager.service "$SYS/multi-user.target.wants/NetworkManager.service"

# Docker
ln -sf /usr/lib/systemd/system/docker.service "$SYS/multi-user.target.wants/docker.service"
ln -sf /usr/lib/systemd/system/docker.socket "$SYS/sockets.target.wants/docker.socket"

# --- Remove releng's network/resolved/iwd enablement (replaced by NetworkManager) ---
rm -f "$SYS/multi-user.target.wants/systemd-networkd.service"
rm -f "$SYS/multi-user.target.wants/systemd-resolved.service"
rm -f "$SYS/multi-user.target.wants/iwd.service"
rm -f "$SYS/multi-user.target.wants/systemd-networkd-wait-online.service"
rm -f "$SYS/sockets.target.wants/systemd-networkd.socket"
rm -f "$SYS/dbus-org.freedesktop.network1.service"
rm -f "$SYS/dbus-org.freedesktop.resolve1.service"

# --- Delete releng's root TTY1 autologin (greetd owns VT1) ---
rm -f "$SYS/getty@tty1.service.d/autologin.conf"
# Clean up empty dir if left behind
rmdir "$SYS/getty@tty1.service.d" 2>/dev/null || true

log "Service symlinks configured."

# ---- 6l. Rewrite profiledef.sh --------------------------------------------
log "Writing AethelOS profiledef.sh…"
cat <<'PDEF' > "$PROFILE_DIR/profiledef.sh"
#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2154
# AethelOS profile definition

iso_name="aethelos"
iso_label="AETHELOS_$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m)"
iso_publisher="AethelOS <https://aethelos.example>"
iso_application="AethelOS Live/Rescue"
iso_version="$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y.%m.%d)"
install_dir="arch"
buildmodes=('iso')
bootmodes=('bios.syslinux.mbr' 'bios.syslinux.eltorito' 'uefi.systemd-boot.esp' 'uefi.systemd-boot.eltorito')
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'xz' '-Xbcj' 'x86' '-b' '1M' '-Xdict-size' '1M')
file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/etc/gshadow"]="0:0:400"
  ["/root"]="0:0:750"
  ["/root/.automated_script.sh"]="0:0:755"
  ["/root/.gnupg"]="0:0:700"
  ["/etc/sudoers.d/10-developer"]="0:0:440"
  ["/usr/local/bin/choose-mirror"]="0:0:755"
  ["/usr/local/bin/Installation_guide"]="0:0:755"
  ["/usr/local/bin/livecd-sound"]="0:0:755"
  ["/usr/local/bin/start-hyprland"]="0:0:755"
  ["/home/developer/"]="1000:1000:700"
)
PDEF
chmod +x "$PROFILE_DIR/profiledef.sh"

log "System configuration complete."

# ---------------------------------------------------------------------------
# Step 7 — Build the ISO with mkarchiso
# ---------------------------------------------------------------------------
log "Starting ISO build (this may take 10-30 minutes)…"

rm -rf "$WORK_DIR" "$OUT_DIR"
mkdir -p "$OUT_DIR"

mkarchiso -v -w "$WORK_DIR" -o "$OUT_DIR" "$PROFILE_DIR"

# Locate the produced ISO
ISO_PATH="$(ls -1 "$OUT_DIR"/*.iso 2>/dev/null | tail -1)"

if [[ -z "$ISO_PATH" || ! -f "$ISO_PATH" ]]; then
    err "mkarchiso completed but no ISO file found in $OUT_DIR"
    exit 1
fi

log "ISO build complete!"
log "Output: $ISO_PATH"
ISO_SIZE="$(du -h "$ISO_PATH" | cut -f1)"
log "Size: $ISO_SIZE"

# ---------------------------------------------------------------------------
# Print one-line QEMU test command
# ---------------------------------------------------------------------------
cat >&2 <<QEMU

=============================================================================
  AethelOS ISO built successfully!

  ISO path:  $ISO_PATH
  Size:      $ISO_SIZE

  Test in QEMU:
  qemu-system-x86_64 -m 4096 -smp 2 -enable-kvm -cpu host -vga virtio -display gtk -cdrom "$ISO_PATH" -boot d

  (Drop -enable-kvm / -cpu host on hosts without KVM.)
  (For GPU accel: add  -device virtio-gpu-gl  if host has virglrenderer.)
=============================================================================
QEMU

echo ""
echo "# Quick-copy QEMU test command:"
echo "qemu-system-x86_64 -m 4096 -smp 2 -enable-kvm -cpu host -vga virtio -display gtk -cdrom \"$ISO_PATH\" -boot d"

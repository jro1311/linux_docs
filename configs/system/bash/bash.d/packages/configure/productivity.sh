# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154

_apply_userjs() {
    local overwrite="$1"
    local source="$2"
    local -a roots=("${!3}")
    local browser_name="$4"
    local profiles=()
    local cap max media_max root dir target

    detect_system

    if [ "$ram_gib" -le 2 ]; then
        cap=32768
        max=1024
        media_max=16384
    elif [ "$ram_gib" -le 4 ]; then
        cap=65536
        max=2048
        media_max=32768
    elif [ "$ram_gib" -le 6 ]; then
        cap=98304
        max=3072
        media_max=49152
    elif [ "$ram_gib" -le 8 ]; then
        cap=131072
        max=5120
        media_max=65536
    else
        cap=262144
        max=8192
        media_max=65536
    fi

    for root in "${roots[@]}"; do
        [ -d "$root" ] || continue
        while IFS= read -r dir; do
            profiles+=("$dir")
        done < <(find "$root" -maxdepth 1 -type d -name '*.default-*')
    done

    if [ "${#profiles[@]}" -eq 0 ]; then
        skipped_configs+=("user.js ($browser_name)")
        return 0
    fi

    for dir in "${profiles[@]}"; do
        target="$dir/user.js"
        copy_config "$overwrite" "$source" "$target" "$browser_name"
        sed -i \
            -e "s/^user_pref(\"browser\.cache\.memory\.capacity\".*/user_pref(\"browser.cache.memory.capacity\", $cap);/" \
            -e "s/^user_pref(\"browser\.cache\.memory\.max_entry_size\".*/user_pref(\"browser.cache.memory.max_entry_size\", $max);/" \
            -e "s/^user_pref(\"media\.memory_cache_max_size\".*/user_pref(\"media.memory_cache_max_size\", $media_max);/" \
            "$target"
    done
}

configure_firefox() {
    local overwrite="${1:-0}"
    local source="$HOME/Documents/linux_docs/configs/applications/firefox/user.js"
    local -a roots=(
        "$HOME/.mozilla/firefox"
        "$HOME/.config/firefox"
        "$HOME/.var/app/org.mozilla.firefox/.mozilla/firefox"
        "$HOME/.var/app/org.mozilla.firefox/config/mozilla/firefox"
    )

    _apply_userjs "$overwrite" "$source" roots[@] "firefox"
}

configure_librewolf() {
    local overwrite="${1:-0}"
    local source="$HOME/Documents/linux_docs/configs/applications/firefox/user.js"

    local -a roots=(
        "$HOME/.librewolf"
        "$HOME/.mozilla/librewolf"
        "$HOME/.config/librewolf/librewolf"
        "$HOME/.var/app/io.gitlab.librewolf-community/.librewolf"
    )

    _apply_userjs "$overwrite" "$source" roots[@] "librewolf"
}

_configure_brave_native() {
    local overwrite="${1:-0}"
    local launch_args="$2"
    local brave_app brave_native

    brave_app="$HOME/.local/share/applications/brave-browser.desktop"
    brave_native="/usr/share/applications/brave-browser.desktop"

    if [ "${overwrite:-0}" -eq 1 ] || [ ! -f "$brave_app" ]; then
        rm -f "$brave_app"
        cat "$brave_native" > "$brave_app"
        sed -i "0,/^Exec=/s|^Exec=.*|Exec=/usr/bin/brave-browser-stable $launch_args %U|" "$brave_app"
        sed -i '/^\(GenericName\|Name\|Comment\)\[[^]]*\]=/d' "$brave_app"
        success_configs+=("brave-browser")
    else
        skipped_configs+=("brave-browser")
    fi
}

_configure_brave_flatpak() {
    local overwrite="${1:-0}"
    local launch_args="$2"
    local brave_app brave_flatpak_sys brave_flatpak_user

    brave_app="$HOME/.local/share/applications/com.brave.Browser.desktop"
    brave_flatpak_sys="/var/lib/flatpak/exports/share/applications/com.brave.Browser.desktop"
    brave_flatpak_user="$HOME/.local/share/flatpak/exports/share/applications/com.brave.Browser.desktop"

    if [ "${overwrite:-0}" -eq 1 ] || [ ! -f "$brave_app" ]; then
        rm -f "$brave_app"

        if [ -f "$brave_flatpak_sys" ]; then
            cat "$brave_flatpak_sys" > "$brave_app"
        elif [ -f "$brave_flatpak_user" ]; then
            cat "$brave_flatpak_user" > "$brave_app"
        fi

        sed -i "0,/^Exec=/s|^Exec=.*|Exec=/usr/bin/flatpak run --branch=stable --arch=x86_64 --command=brave --file-forwarding com.brave.Browser $launch_args @@u %U @@|" "$brave_app"
        sed -i '' '/^\(GenericName\|Name\|Comment\)\[[^]]*\]=/d' "$brave_app"

        success_configs+=("brave-browser")
    else
        skipped_configs+=("brave-browser")
    fi
}

configure_brave() {
    local overwrite="${1:-0}"
    local launch_args=""
    local dir cap

    skipped=0

    detect_system

    if [ "$tmp_fs" = "tmpfs" ]; then
        dir="/tmp"
    else
        dir="/dev/shm"
    fi

    if [ "$ram_gib" -le 2 ]; then
        cap=33554432
    elif [ "$ram_gib" -le 4 ]; then
        cap=67108864
    elif [ "$ram_gib" -le 6 ]; then
        cap=100663296
    elif [ "$ram_gib" -le 8 ]; then
        cap=134217728
    else
        cap=268435456
    fi

    mkdir -p "$HOME/.local/share/applications"
    mkdir -p "$dir/brave-cache"
    launch_args="--disk-cache-dir=$dir/brave-cache --media-cache-dir=$dir/brave-cache --disk-cache-size=$cap"

    if pkg_installed_pm "brave-browser"; then
        _configure_brave_native "$overwrite" "$launch_args"

    elif pkg_installed_flatpak "com.brave.Browser"; then
        _configure_brave_flatpak "$overwrite" "$launch_args"
    else
        skipped_configs+=("brave-browser")
        return 0
    fi
}

configure_micro() {
    local overwrite="${1:-0}"
    local source="$HOME/Documents/linux_docs/configs/applications/micro/settings.json"
    local target="$HOME/.config/micro/settings.json"

    copy_config "$overwrite" "$source" "$target" "micro"
}

configure_nano() {
    local overwrite="${1:-0}"
    local source="$HOME/Documents/linux_docs/configs/applications/nanorc"
    local target="$HOME/.config/nano/nanorc"
    local sys_target="/etc/nanorc"
    local file

    copy_config "$overwrite" "$source" "$target"
    copy_config "$overwrite" "$source" "$sys_target"

    if [ -d /usr/share/nano/extra ]; then
        for file in "$target" "$sys_target"; do
            if ! grep -Fxq 'include "/usr/share/nano/extra/*.nanorc"' "$file"; then
                printf '%s\n' 'include "/usr/share/nano/extra/*.nanorc"' |
                    sudo tee -a "$file" >/dev/null
            fi
        done
    fi

    if [ -d /usr/share/nano-syntax-highlighting ]; then
        for file in "$target" "$sys_target"; do
            if ! grep -Fxq 'include "/usr/share/nano-syntax-highlighting/*.nanorc"' "$file"; then
                printf '%s\n' 'include "/usr/share/nano-syntax-highlighting/*.nanorc"' |
                    sudo tee -a "$file" >/dev/null
            fi
        done
    fi
}

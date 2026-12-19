# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154

configure_corectrl() {
    local exec
    exec="corectrl"

    detect_system

    sudo mkdir -p /etc/polkit-1/rules.d
    sudo tee /etc/polkit-1/rules.d/90-corectrl.rules >/dev/null <<-EOF
polkit.addRule(function(action, subject) {
    if ((action.id == 'org.corectrl.helper.init' ||
         action.id == 'org.corectrl.helperkiller.init') &&
        subject.local == true &&
        subject.active == true &&
        subject.isInGroup("$(id -gn)")) {
            return polkit.Result.YES;
    }
});
EOF

    if [ "${amd_gpu_detected:-0}" -eq 1 ]; then
        add_kernel_parameter "amdgpu.ppfeaturemask=0xffffffff"
    fi

    create_autostart_entry "corectrl" "corectrl"
}

configure_lact() {
    local svc=/etc/systemd/system/lactd.service

    detect_system

    if [ -f "$svc" ] && ! grep -q "^ExecStart=/usr/bin/lactd" "$svc"; then
        sudo rm -f "$svc"
        sudo systemctl daemon-reload
    fi

    enable_service "lactd"

    if [ "${amd_gpu_detected:-0}" -eq 1 ]; then
        add_kernel_parameter "amdgpu.ppfeaturemask=0xffffffff"
    fi
}

configure_mangohud() {
    if ! command -v mangohud >/dev/null 2>&1; then
        skipped_configs+=("mangohud")
        return 0
    fi

    local overwrite="${1:-0}"
    local source="$HOME/Documents/linux_docs/configs/applications/MangoHud.conf"
    local target="$HOME/.config/MangoHud/MangoHud.conf"

    if [ "${overwrite:-0}" -eq 1 ] || [ ! -f "$target" ]; then
        copy_config "$overwrite" "$source" "$target"
        detect_system

        if [ -z "$refresh_rate" ]; then
            refresh_rate=$(input_positive_integer "display refresh rate")
            max_fps_target=$(( (refresh_rate * 10000) / (10000 + refresh_rate) ))
        fi

        # Descending reference caps (excluding max_fps_target and trailing 0)
        local -a tiers=(480 360 240 180 120 90 75 60 30)
        local -i start_index

        # Pick the starting index in tiers based on refresh rate
        if [ "$refresh_rate" -le 55 ]; then
            start_index=${#tiers[@]}
        elif [ "$refresh_rate" -le 60 ]; then
            start_index=8
        elif [ "$refresh_rate" -le 75 ]; then
            start_index=7
        elif [ "$refresh_rate" -le 90 ]; then
            start_index=6
        elif [ "$refresh_rate" -le 120 ]; then
            start_index=5
        elif [ "$refresh_rate" -le 180 ]; then
            start_index=4
        elif [ "$refresh_rate" -le 240 ]; then
            start_index=3
        elif [ "$refresh_rate" -le 360 ]; then
            start_index=2
        elif [ "$refresh_rate" -le 480 ]; then
            start_index=1
        else
            start_index=0
        fi

        fps_list="$max_fps_target"

        for ((i = start_index; i < ${#tiers[@]}; i++)); do
            fps_list="$fps_list,${tiers[i]}"
        done

        fps_list="$fps_list,0"

        sed -i "s/^fps_limit=.*/fps_limit=$fps_list/" "$target"

        mkdir -p "$HOME/Documents/mangohud/logs"
        if ! grep -Fq "output_folder" "$HOME/.config/MangoHud/MangoHud.conf"; then
            echo "output_folder=$HOME/Documents/mangohud/logs" >> "$HOME/.config/MangoHud/MangoHud.conf"
        fi
    else
        skipped_configs+=("mangohud")
    fi
}

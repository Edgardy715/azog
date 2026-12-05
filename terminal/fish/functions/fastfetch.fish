function fastfetch --wraps fastfetch --description 'Azog system summary in Matugen colors'
    if test (count $argv) -gt 0
        command fastfetch $argv
        return $status
    end
    set -l config_dir $HOME/.config
    set -q XDG_CONFIG_HOME; and set config_dir $XDG_CONFIG_HOME
    set -l cache_dir $HOME/.cache
    set -q XDG_CACHE_HOME; and set cache_dir $XDG_CACHE_HOME
    set -l profile_dir "$config_dir/fastfetch"
    if set -q KITTY_WINDOW_ID; and command python3 "$profile_dir/theme.py" --display
        command fastfetch --config "$cache_dir/fastfetch/azog/header.jsonc" --logo none
    else
        command fastfetch --config "$profile_dir/header.jsonc" --logo "$profile_dir/azog-header.png"
    end
    # Los datos aparecen fila a fila (~30 ms); AZOG_REDUCED_MOTION=1 los imprime de golpe.
    if set -q AZOG_REDUCED_MOTION; or not isatty stdout
        command fastfetch --config "$profile_dir/config.jsonc"
    else
        command fastfetch --config "$profile_dir/config.jsonc" | while read -l line
            echo $line
            sleep 0.03
        end
    end
end

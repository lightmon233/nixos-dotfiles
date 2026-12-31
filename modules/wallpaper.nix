{ config, pkgs, lib, ... }:

let
  homeDir = config.home.homeDirectory;
  wallpaperDir = "${homeDir}/Wallpapers";
  stateFile = "${homeDir}/.cache/current-wallpaper";
  fehbg = "${homeDir}/.fehbg";
  walCss = "${homeDir}/.cache/wal/colors-waybar.css";
  walXres = "${homeDir}/.cache/wal/colors.Xresources";
  walJson = "${homeDir}/.cache/wal/colors.json";
  hyprBorderConf = "${homeDir}/.cache/wal/hyprland-border.conf";

  setWallpaper = pkgs.writeShellApplication {
    name = "set-wallpaper";
    runtimeInputs = with pkgs; [
      pywal # 若你的 nixpkgs 只有 pywal16，请替换
      feh
      xrdb
      swaybg
      waybar
      jq
      findutils
      coreutils
      procps
    ];
    text = ''
      WALLPAPER_DIR="${wallpaperDir}"
      STATE_FILE="${stateFile}"
      FEHBG="${fehbg}"
      WAL_CSS="${walCss}"
      WAL_XRES="${walXres}"
      WAL_JSON="${walJson}"
      HYPR_BORDER="${hyprBorderConf}"

      BACKEND="auto"
      MODE="restore"
      TARGET=""

      while [ "$#" -gt 0 ]; do
        case "$1" in
          --backend)
            BACKEND="''${2:-auto}"
            shift 2
            ;;
          --pick)
            MODE="pick"
            shift
            ;;
          --restore)
            MODE="restore"
            shift
            ;;
          *)
            TARGET="$1"
            shift
            ;;
        esac
      done

      if [ "$BACKEND" = "auto" ]; then
        if [ -n "''${WAYLAND_DISPLAY:-}" ]; then
          BACKEND="wayland"
        else
          BACKEND="x11"
        fi
      fi

      mkdir -p "${homeDir}/.cache" "${homeDir}/.cache/wal" "$WALLPAPER_DIR"

      WALLPAPER=""
      if [ -n "$TARGET" ] && [ -f "$TARGET" ]; then
        WALLPAPER="$TARGET"
      elif [ "$MODE" = "restore" ] && [ -f "$STATE_FILE" ]; then
        WALLPAPER="$(cat "$STATE_FILE")"
      fi

      if [ -z "$WALLPAPER" ] || [ ! -f "$WALLPAPER" ]; then
        WALLPAPER="$(find "$WALLPAPER_DIR" -type f \
          \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) \
          | shuf -n 1 || true)"
      fi

      if [ -z "$WALLPAPER" ] || [ ! -f "$WALLPAPER" ]; then
        if [ "$BACKEND" = "x11" ]; then
          feh --bg-color "#2e3440" &
        fi
        exit 0
      fi

      printf '%s\n' "$WALLPAPER" > "$STATE_FILE"
      wal -i "$WALLPAPER" -n -q

      # 顺手导出一份 Hyprland 边框色片段，方便后续复用
      if [ -f "$WAL_JSON" ]; then
        c1="$(jq -r '.colors.color4 // "#33ccff"' "$WAL_JSON" | tr -d '#')"
        c2="$(jq -r '.colors.color6 // "#00ff99"' "$WAL_JSON" | tr -d '#')"
        printf 'general:col.active_border = rgba(%sEE) rgba(%sEE) 45deg\n' "$c1" "$c2" > "$HYPR_BORDER"
      fi

      if [ "$BACKEND" = "x11" ]; then
        feh --bg-fill "$WALLPAPER"
        if [ -f "$WAL_XRES" ]; then
          xrdb -merge "$WAL_XRES" || true
        fi
        [ -x "$FEHBG" ] && true
      else
        pkill -x swaybg 2>/dev/null || true
        pkill -x .swaybg-wrapped 2>/dev/null || true
        swaybg -i "$WALLPAPER" -m fill >/dev/null 2>&1 &

        if [ -f "$WAL_CSS" ]; then
          if pgrep -x waybar >/dev/null 2>&1 || pgrep -x .waybar-wrapped >/dev/null 2>&1; then
            pkill -USR2 -x waybar 2>/dev/null || pkill -USR2 -x .waybar-wrapped 2>/dev/null || true
          else
            waybar >/dev/null 2>&1 &
          fi
        fi
      fi
    '';
  };
in
{
  home.packages = [
    pkgs.feh
    setWallpaper
  ];

  xsession = {
    enable = true;
    initExtra = ''
      if [ "''${XDG_CURRENT_DESKTOP:-}" = "dwm" ] || [ "''${XDG_CURRENT_DESKTOP:-}" = "none+dwm" ]; then
        ${setWallpaper}/bin/set-wallpaper --backend x11 --restore
      fi
    '';
  };
}


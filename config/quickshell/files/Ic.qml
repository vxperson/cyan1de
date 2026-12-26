import QtQuick
import "shared"

// Nerd Font glyph mapping for the Material-style icon names used by Files.
// The pixel icon set swaps each mapped glyph for a crisp pixel-art sprite while
// the regular set keeps the original Nerd Font glyph.
Item {
    id: root
    property string name: ""
    property real size: 22
    property color color: Theme.text

    readonly property var glyphs: ({
        "home": "󰋜", "folder": "󰉋", "folder_open": "󰝰",
        "folder_outline": "󰉖", "star": "󰓎", "star_outline": "󰓒",
        "delete": "󰆴", "delete_outline": "󰧧", "delete_forever": "󰗨",
        "arrow_back": "󰁍", "arrow_forward": "󰁔",
        "arrow_upward": "󰁝", "arrow_downward": "󰁔",
        "search": "󰍉", "close": "󰅖",
        "grid_view": "󰕰", "view_list": "󰕲", "sort": "󰒺",
        "info": "󰋼", "more_vert": "󰇙", "add": "󰐕",
        "create_new_folder": "󰉗", "note_add": "󰎜",
        "content_copy": "󰆏", "content_cut": "󰆐",
        "content_paste": "󰆒", "edit": "󰏫", "rename": "󰏫",
        "archive": "󰀼", "unarchive": "󰀼",
        "folder_zip": "󰛫", "image": "󰋩", "movie": "󰎁",
        "music_note": "󰎇", "file_document": "󰈙",
        "description": "󰈙", "code_tags": "󰅴",
        "code": "󰅴", "file_pdf_box": "󰈦",
        "picture_as_pdf": "󰈦", "rocket_launch": "󱓞",
        "file_outline": "󰈤", "draft": "󰈤",
        "bookmark": "󰃀", "bookmark_outline": "󰃃",
        "bookmark_add": "󰃄", "bookmark_remove": "󰃆",
        "harddisk": "󰋊", "usb": "󰕓",
        "computer": "󰟀", "desktop_classic": "󰟀",
        "clock": "󰥔", "schedule": "󰅐",
        "clock_outline": "󰅐", "chevron_right": "󰅂",
        "chevron_left": "󰅁", "chevron_down": "󰅀",
        "chevron_up": "󰅃", "play": "󰐊",
        "play_arrow": "󰐊", "play_circle": "󰐌",
        "check": "󰄬", "check_circle": "󰗠",
        "refresh": "󰑐", "eject": "󰇪",
        "link": "󰌷", "terminal": "󰞷",
        "console": "󰆍", "tab": "󰓩",
        "open_in_new": "󰏌", "apps": "󰀻",
        "photo_library": "󰋹", "visibility": "󰈈",
        "wallpaper": "󰸉", "select_all": "󰒆",
        "restore_from_trash": "󰦛", "restore": "󰦛",
        "progress_activity": "󰝲", "loading": "󰝲",
        "photo_size_select_small": "󰋩",
        "block": "󰅖", "download": "󰇚",
        "desktop_windows": "󰍹", "hard_drive": "󰋊",
        "check_box": "󰄲", "check_box_outline_blank": "󰄱",
        "radio_button_unchecked": "󰝥", "warning": "󰀪",
        "pause": "󰏤", "minus": "󰍴", "plus": "󰐕",
        "fit_screen": "󱣴", "search_off": "󰍉",
        "window_minimize": "󰖰", "window_maximize": "󰖯",
        "window_restore": "󰖲", "window_close": "󰅖",
        "pin": "󰐃", "pin_off": "󰐄", "lock_open": "󰌿",
        "fullscreen": "󰊓", "fullscreen_exit": "󰊔", "save": "󰆓",
        "error": "󰅚", "folder_open_outline": "󰷏"
    })

    implicitWidth: Math.round(root.size)
    implicitHeight: Math.round(root.size)

    PixelGlyph {
        anchors.centerIn: parent
        name: root.name
        glyph: root.glyphs[root.name] || "•"
        fontFamily: Theme.iconFont
        pixelSize: Math.round(root.size)
        pixelIconSize: Math.max(16, Math.round(root.size))
        pixelArt: Theme.pixelIcons
        color: root.color
    }
}

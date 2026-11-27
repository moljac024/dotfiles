-- Save the current video frame as an image.
--
-- Saves next to the video file when that folder is writable, otherwise into
-- the fallback folder (streams/URLs, read-only dirs, Flatpak sandbox limits).
--
-- Filename: <media-title>_<playback-pos>_<YYYYmmdd-HHMMSS>[-N].<ext>
-- e.g. "My Movie_01-23-45.678_20261118-142233.png"
--
-- Bindings live in input.conf:
--   s        script-binding save_frame/save-frame          (video only, no subs/OSD)
--   S        script-binding save_frame/save-frame-subs     (with subtitles)
--
-- Options (script-opts/save-frame.conf):
--   next_to_video=yes
--   dir=~/Pictures/mpv-frames   (fallback)
--   format=png

local mp = require("mp")
local msg = require("mp.msg")
local utils = require("mp.utils")
local options = require("mp.options")

local opts = {
    next_to_video = true,
    dir = "~/Pictures/mpv-frames",
    format = "png",
}
options.read_options(opts, "save-frame")

local function sanitize(s)
    s = s:gsub("[/\\:*?\"<>|%c]", "_"):gsub("%s+", " ")
    s = s:gsub("^[%s%.]+", ""):gsub("[%s%.]+$", "")
    if #s > 120 then s = s:sub(1, 120) end
    return s ~= "" and s or "frame"
end

local function file_exists(path)
    return utils.file_info(path) ~= nil
end

local function ensure_dir(dir)
    local info = utils.file_info(dir)
    if info and info.is_dir then return true end
    local res = mp.command_native({
        name = "subprocess",
        args = { "mkdir", "-p", dir },
        playback_only = false,
    })
    return res and res.status == 0
end

local function unique_path(dir, base, ext)
    local path = utils.join_path(dir, base .. "." .. ext)
    local n = 1
    while file_exists(path) do
        n = n + 1
        path = utils.join_path(dir, string.format("%s-%d.%s", base, n, ext))
    end
    return path
end

-- Directory of the current file if it is a local file, else nil.
local function video_dir()
    local path = mp.get_property("path")
    if not path or path:find("^%a[%w+.-]*://") then return nil end
    path = utils.join_path(mp.get_property("working-directory") or "", path)
    local dir = utils.split_path(path)
    local info = utils.file_info(dir)
    return info and info.is_dir and dir or nil
end

local function try_save(dir, base, flags)
    local path = unique_path(dir, base, opts.format)
    if mp.commandv("screenshot-to-file", path, flags) and file_exists(path) then
        return path
    end
    return nil
end

local function save(flags)
    if not mp.get_property_bool("vo-configured") then
        mp.osd_message("save-frame: no video")
        return
    end

    local title = mp.get_property("filename/no-ext") or mp.get_property("media-title") or "frame"
    local pos = mp.get_property_osd("time-pos/full") or mp.get_property_osd("time-pos") or "0"
    local base = string.format("%s_%s_%s",
        sanitize(title),
        sanitize(pos:gsub(":", "-")),
        os.date("%Y%m%d-%H%M%S"))

    local saved
    local vdir = opts.next_to_video and video_dir()
    if vdir then
        saved = try_save(vdir, base, flags)
        if not saved then msg.info(vdir .. " not writable, using fallback dir") end
    end

    if not saved then
        local dir = mp.command_native({ "expand-path", opts.dir })
        if not ensure_dir(dir) then
            mp.osd_message("save-frame: cannot create " .. dir, 3)
            msg.error("cannot create directory " .. dir)
            return
        end
        saved = try_save(dir, base, flags)
    end

    if saved then
        mp.osd_message("Saved: " .. saved, 3)
        msg.info("saved " .. saved)
    else
        mp.osd_message("save-frame: failed to save frame", 3)
    end
end

mp.add_key_binding(nil, "save-frame", function() save("video") end)
mp.add_key_binding(nil, "save-frame-subs", function() save("subtitles") end)

--[[
Track to Folders (eowLabs) v1.0.1
@description Track to Folders (eowLabs)
@version 1.0.1
@author eowLabs
Native REAPER Docker support with persistent Dock/Undock and Docker selector.
v1.0.1: first-launch license acceptance, with persistent agreement revision.
v1.0.0: first major release; existing v0.1.4 functionality retained.
v0.1.4: vertically centered header columns and persistent collapsible
Assignment Preview / Results, opened automatically for new previews and results.
v0.1.3: updated eowLabs contact email.
v0.1.2: release date and email in the header; independently collapsible
source, assignment, selected-rule and global-preset sections, with saved states.
v0.1.1: responsive embedded eowLabs artwork and persistent optional title header.
v0.1.0: preserve the active Docker tab on automatic startup where supported;
manual launches remain unchanged. Safe migration of the managed startup entry.
v0.0.9: collapsible Display Preferences, five persistent RGB colors,
hex input, native color pickers and a safe display reset.
v0.0.8: opt-in native REAPER startup, duplicate-instance guard and safe
startup-file integration. Existing presets, docking and engine are unchanged.
v0.0.7: adjustable 12–24 px text, bold section headings, high contrast,
responsive spacing and persistent text size. Track organization is unchanged.
v0.0.6: insert moved tracks immediately after the destination folder header,
preserving their source order. Existing subtrees follow unchanged.
v0.0.5: restore folder depths in project order, opening parents before
closing children; verify the complete hierarchy and report expected/actual values.
Requires ReaImGui. Existing v1/v2 .towpreset files remain compatible.
Only direct non-folder children of the uniquely named source folder move.
Nested source folders stay intact. Destinations may be nested outside source.
An empty kept source is a normal track; REAPER requires a child for a folder.
Preview and confirmation precede every move. Stop playback before applying.
]]
local SCRIPT_TITLE = "Track to Folders (eowLabs)"
local SCRIPT_VERSION = "1.0.1"
local SCRIPT_DATE = "2026.12.26"
local SCRIPT_EMAIL = "labs@electricowlworks.com"
local PRESET_DIR = reaper.GetResourcePath() .. "/TrackOrganizerPresets"
local DOCK_EXTSECTION = "eowLabs.TrackToFolders"

-- Complete agreement, shown in the first-launch dialog and in the manual.
local LICENSE_REVISION = "2026.12.26"
local LICENSE_TEXT = [=[
Software License, Terms of Use and Disclaimer
Copyright © 2026 Electric Owl Works LLC. All rights reserved.

1. Acceptance of Terms
By downloading, installing or using this software after being presented with these terms, the user acknowledges acceptance of this Software License, Terms of Use and Disclaimer. Users who do not agree to these terms must not download, install or use the software.

2. Free Software License
eowLABS software is provided free of charge for personal, educational, professional and commercial use. No licensing fees or royalties are required for its authorized use.

3. Intellectual Property
Electric Owl Works LLC reserves all intellectual property rights it holds in the software, source code, documentation, graphics and branding. Permission to use the software does not constitute a transfer of ownership.

Except as permitted by applicable law, modification, redistribution, resale or incorporation of the software into another distributed software product requires prior written permission from Electric Owl Works LLC.

4. Use at Your Own Risk
The user assumes responsibility for the installation, operation and use of the software. Use of the software is entirely at the user's own risk.

Users are responsible for maintaining appropriate backups of their projects, audio files, presets, settings and other data before using the software.

5. Disclaimer of Warranties
The software and accompanying documentation are supplied AS IS and AS AVAILABLE. To the fullest extent permitted by applicable law, Electric Owl Works LLC disclaims all express, implied and statutory warranties, including merchantability, suitability for a particular purpose, accuracy, reliability, compatibility and noninfringement.

No guarantee is made that the software will operate without errors, interruptions or unintended behavior.

6. Limitation and Release of Liability
TO THE MAXIMUM EXTENT PERMITTED BY APPLICABLE LAW, THE USER AGREES TO RELEASE ELECTRIC OWL WORKS LLC, EOWLABS, CHARLES H. ROOT, III, AND THEIR RESPECTIVE DEVELOPERS, CONTRIBUTORS AND REPRESENTATIVES FROM CLAIMS, LOSSES AND DAMAGES ARISING FROM THE INSTALLATION, USE, MISUSE OR INABILITY TO USE THE SOFTWARE, INCLUDING CLAIMS ARISING FROM ORDINARY NEGLIGENCE WHERE SUCH RELEASE IS LAWFUL.

This includes direct, indirect, incidental, consequential, special and punitive damages, loss or corruption of data, loss of revenue or profits, business interruption, project damage and equipment damage, regardless of the legal basis of the claim.

Nothing in these terms excludes or limits liability that cannot lawfully be excluded or limited.

7. Compatibility and Third-Party Software
eowLABS software is independently developed and is not affiliated with, sponsored by or endorsed by Cockos Incorporated. REAPER and any required third-party extensions remain subject to their respective licenses and terms of use.

8. Updates and Technical Support
Electric Owl Works LLC is under no obligation to provide technical support, maintenance, updates, bug fixes or continued compatibility with future versions of REAPER or other software.

9. Governing Law and Severability
These terms shall be governed by the applicable laws of the State of New York and the United States, subject to any mandatory legal protections applicable to the user.

If any provision is determined to be unenforceable, the remaining provisions shall remain in effect to the extent permitted by law.

Electric Owl Works LLC
South Wales, New York, USA
electricowlworks.com
labs@electricowlworks.com
]=]

if not reaper.ImGui_CreateContext then
  reaper.ShowMessageBox("Install ReaImGui via ReaPack and restart REAPER.", SCRIPT_TITLE, 0)
  return
end
-- This flag is session-only, never written to reaper-extstate.ini.
-- The exit callback releases it when the script is closed or stopped.
if not rawget(_G,"TRACK_ORGANIZER_TEST") and reaper.GetExtState
    and reaper.SetExtState and reaper.atexit then
  if reaper.GetExtState(DOCK_EXTSECTION,"runtime_active")=="1" then return end
  reaper.atexit(function()
    if reaper.DeleteExtState then reaper.DeleteExtState(DOCK_EXTSECTION,"runtime_active",false)
    else reaper.SetExtState(DOCK_EXTSECTION,"runtime_active","",false) end
  end)
  reaper.SetExtState(DOCK_EXTSECTION,"runtime_active","1",false)
  -- On REAPER versions supporting action options, ignore repeat launches.
  if reaper.set_action_options then reaper.set_action_options(2) end
end
local docking_supported = reaper.ImGui_ConfigFlags_DockingEnable
  and reaper.ImGui_SetNextWindowDockID and reaper.ImGui_GetWindowDockID
local ctx = reaper.ImGui_CreateContext(SCRIPT_TITLE,
  docking_supported and reaper.ImGui_ConfigFlags_DockingEnable() or 0)

local rules = {
  { mode = "Wildcard", pattern = "Guitar*", folder = "Guitars" },
  { mode = "Wildcard", pattern = "Vox*", folder = "Vocals" },
  { mode = "Wildcard", pattern = "Bass*", folder = "Bass" },
}

local selected_rule = 1
local preset_names = {}
local selected_preset = ""
local preset_name_input = "My Track Layout"
local status = "Ready. Enter a source folder or click Organize Tracks."
local status_is_error = false
local window_open = true
local preview_lines = { "No preview generated yet." }
local source_folder_name = ""
local keep_empty_source_folder = true
local create_missing_folders = true
local pending_plan, requested_action = nil, nil

-- REAPER Docker IDs are the complement of the zero-based docker index:
-- -1 through -16 select native REAPER dockers, 0 undocks the window.
-- Store the actual position and the last selected Docker separately so
-- reopening the script and toggling docking restore the user's preferences.
local docker_positions = { [0]="Bottom", [1]="Left", [2]="Top",
                           [3]="Right", [4]="Floating docker" }
local function valid_docker(id)
  return type(id)=="number" and id%1==0 and id>=-16 and id<=-1
end
local function get_dock_setting(key)
  return reaper.GetExtState and tonumber(reaper.GetExtState(DOCK_EXTSECTION,key)) or nil
end
local function save_dock_setting(key,value)
  if reaper.SetExtState then reaper.SetExtState(DOCK_EXTSECTION,key,tostring(value),true) end
end
-- Native REAPER startup integration. The managed entry is deliberately
-- independent of our filename: ExtState stores the registered Main action
-- ID, so future releases can reuse the same entry.
local STARTUP_KEY = "startup_enabled"
local STARTUP_COMMAND_KEY = "startup_action"
local STARTUP_PATH = reaper.GetResourcePath() .. "/Scripts/__startup.lua"
local STARTUP_BEGIN = "-- BEGIN eowLabs.TrackToFolders managed startup"
local STARTUP_END = "-- END eowLabs.TrackToFolders managed startup"
local LEGACY_STARTUP_BLOCK = [=[-- BEGIN eowLabs.TrackToFolders managed startup v1
-- Managed by the Track to Folders (eowLabs) GUI. Safe to leave when disabled.
do
  local r, section = reaper, "eowLabs.TrackToFolders"
  if r.GetExtState(section, "startup_enabled") == "1"
      and r.GetExtState(section, "runtime_active") ~= "1" then
    local name = r.GetExtState(section, "startup_action")
    local command = name:match("^_RS[%w_]+$") and r.NamedCommandLookup(name) or 0
    if command > 0 then
      local ok, err = pcall(r.Main_OnCommand, command, 0)
      if not ok then
        r.ShowConsoleMsg("Track to Folders (eowLabs): startup failed: " .. tostring(err) .. "\n")
      end
    else
      r.ShowConsoleMsg("Track to Folders (eowLabs): startup action unavailable. Load the script in the Main Action List and re-enable automatic startup.\n")
    end
  end
end
-- END eowLabs.TrackToFolders managed startup v1

]=]

local STARTUP_BLOCK = [=[-- BEGIN eowLabs.TrackToFolders managed startup v2
-- Managed by the Track to Folders (eowLabs) GUI. Safe to leave when disabled.
do
  local r, section = reaper, "eowLabs.TrackToFolders"
  if r.GetExtState(section, "startup_enabled") == "1"
      and r.GetExtState(section, "runtime_active") ~= "1" then
    local name = r.GetExtState(section, "startup_action")
    local command = name:match("^_RS[%w_]+$") and r.NamedCommandLookup(name) or 0
    if command > 0 then
      -- Ephemeral launch marker: never write this into the saved preferences.
      -- The invoked action consumes it. The timestamp also prevents a stale
      -- marker from affecting a much later manual launch.
      local stamp = r.time_precise and r.time_precise() or os.time()
      r.SetExtState(section, "startup_dispatch", name .. "|" .. tostring(stamp), false)
      local ok, err = pcall(r.Main_OnCommand, command, 0)
      if not ok then
        r.SetExtState(section, "startup_dispatch", "", false)
        r.ShowConsoleMsg("Track to Folders (eowLabs): startup failed: " .. tostring(err) .. "\n")
      end
    else
      r.ShowConsoleMsg("Track to Folders (eowLabs): startup action unavailable. Load the script in the Main Action List and re-enable automatic startup.\n")
    end
  end
end
-- END eowLabs.TrackToFolders managed startup v2

]=]

local function get_startup_setting(key)
  return reaper.GetExtState and reaper.GetExtState(DOCK_EXTSECTION,key) or ""
end
local function startup_enabled()
  return get_startup_setting(STARTUP_KEY)=="1"
end
local function current_named_action()
  if not (reaper.get_action_context and reaper.ReverseNamedCommandLookup and reaper.NamedCommandLookup) then
    return nil,"REAPER's Action List APIs are unavailable."
  end
  local _,_,section,command=reaper.get_action_context()
  if section~=0 or not command or command<=0 then
    return nil,"Load this script in the Main Action List and run it from there before enabling automatic startup."
  end
  local name=reaper.ReverseNamedCommandLookup(command)
  if type(name)~="string" or name=="" then
    return nil,"Could not identify the registered script action. Load the script in the Main Action List."
  end
  if name:sub(1,1)~="_" then name="_"..name end
  if not name:match("^_RS[%w_]+$") or reaper.NamedCommandLookup(name)~=command then
    return nil,"Could not verify the registered script action. Automatic startup was not changed."
  end
  return name
end

-- The native v2 launcher sets a short-lived marker immediately before
-- dispatch. Match it to this exact registered action and consume it.
local function consume_startup_dispatch()
  if not (reaper.GetExtState and reaper.SetExtState) then return false end
  local marker=get_startup_setting("startup_dispatch")
  local name,stamp=marker:match("^(_RS[%w_]+)|(.+)$")
  if not name then return false end
  local action=current_named_action()
  if action~=name then return false end
  if reaper.DeleteExtState then reaper.DeleteExtState(DOCK_EXTSECTION,"startup_dispatch",false)
  else reaper.SetExtState(DOCK_EXTSECTION,"startup_dispatch","",false) end
  local when=tonumber(stamp)
  local now=reaper.time_precise and reaper.time_precise() or os.time()
  return startup_enabled() and get_startup_setting(STARTUP_COMMAND_KEY)==action
    and when~=nil and now>=when and now-when<=10
end

-- Read in binary mode so existing startup code, including its line endings,
-- is preserved byte for byte. Only ENOENT means the file is absent.
local function read_startup_file(path)
  local f,err,code=io.open(path,"rb")
  if not f then return nil,err,code==2 end
  local data,read_err=f:read("*a")
  local closed,close_err=f:close()
  if not data or not closed then return nil,read_err or close_err,false end
  return data,nil,false
end
local function unused_startup_path(base)
  for i=1,1000 do
    local path=base.."-"..os.date("%Y%m%d-%H%M%S").."-"..i
    local data,err,missing=read_startup_file(path)
    if missing then return path end
    if data==nil then return nil,err end
  end
  return nil,"Could not allocate a unique startup backup or temporary file."
end
local function write_startup_file(path,data)
  local f,err=io.open(path,"wb")
  if not f then return false,err end
  local written,write_err=f:write(data)
  local closed,close_err=f:close()
  if not written or not closed then return false,write_err or close_err end
  local check,check_err=read_startup_file(path)
  if check~=data then return false,check_err or "File verification failed." end
  return true
end

-- Preserve a UTF-8 BOM and any Lua shebang at the very beginning of the
-- original file. Prepending a scoped block also supports a final return in
-- an existing __startup.lua, which would make appending invalid Lua.
local function split_startup_header(data)
  local prefix,body="",data
  if body:sub(1,3)=="\239\187\191" then
    prefix,body=body:sub(1,3),body:sub(4)
  end
  if body:sub(1,1)=="#" then
    local newline=body:find("\n",1,true)
    if newline then
      prefix,body=prefix..body:sub(1,newline),body:sub(newline+1)
    else
      prefix,body=prefix..body.."\n",""
    end
  end
  return prefix,body
end
local function ensure_startup_entry()
  local old,read_err,missing=read_startup_file(STARTUP_PATH)
  if not old and not missing then
    return false,"Could not read REAPER's startup file: "..tostring(read_err)
  end
  if old then
    local chunk,syntax_err=loadfile(STARTUP_PATH,"t",{})
    if not chunk then
      return false,"Existing startup script is not valid Lua. It was not modified: "..tostring(syntax_err)
    end
  end
  local prefix,body=split_startup_header(old or "")
  local function strip_known_prefix(text,block)
    if text:sub(1,#block)==block then return text:sub(#block+1) end
    local crlf=block:gsub("\n","\r\n")
    if text:sub(1,#crlf)==crlf then return text:sub(#crlf+1) end
  end
  local function has_managed_marker(text)
    return text:find(STARTUP_BEGIN,1,true) or text:find(STARTUP_END,1,true)
  end
  local current_rest=strip_known_prefix(body,STARTUP_BLOCK)
  if current_rest and not has_managed_marker(current_rest) then
    return true -- Current entry already installed.
  end
  local old_rest=strip_known_prefix(body,LEGACY_STARTUP_BLOCK)
  if old_rest and not has_managed_marker(old_rest) then
    -- Upgrade only our exact, unedited v1 block. Preserve the complete
    -- remaining byte sequence, including CRLF and trailing return statements.
    body=old_rest
  elseif has_managed_marker(body) then
    return false,"An edited or duplicate eowLabs startup entry was found. The startup file was not modified."
  end
  local candidate=prefix..STARTUP_BLOCK..body
  -- Stage and verify in the same directory. The actual update on macOS/Linux
  -- is a same-filesystem atomic rename. Fail safely if replacement is denied.
  local temp,err=unused_startup_path(STARTUP_PATH..".eowLabs-tmp")
  if not temp then return false,tostring(err) end
  local ok,write_err=write_startup_file(temp,candidate)
  if not ok then os.remove(temp); return false,"Could not stage startup file: "..tostring(write_err) end
  local compiled,syntax_err=loadfile(temp,"t",{})
  if not compiled then
    os.remove(temp)
    return false,"Startup entry did not pass syntax validation: "..tostring(syntax_err)
  end
  local backup
  if old~=nil then
    backup,err=unused_startup_path(STARTUP_PATH..".eowLabs-backup")
    if not backup then os.remove(temp); return false,tostring(err) end
    ok,write_err=write_startup_file(backup,old)
    if not ok then
      os.remove(temp); os.remove(backup)
      return false,"Could not back up the existing startup script: "..tostring(write_err)
    end
  end
  -- Do not overwrite a file that changed while the candidate was staged.
  local current,current_err,current_missing=read_startup_file(STARTUP_PATH)
  if current~=old or (old==nil and not current_missing) then
    os.remove(temp)
    return false,"Startup file changed during installation. No replacement was made. "..tostring(current_err or "")
  end
  local installed,rename_err=os.rename(temp,STARTUP_PATH)
  if not installed then
    -- Some Windows Lua builds cannot rename over an existing file. In that
    -- case leave the original untouched, and report instead of deleting it.
    os.remove(temp)
    return false,"Could not safely install startup entry: "..tostring(rename_err)
  end
  return true,nil,backup
end

local function configure_startup(enable)
  if not (reaper.GetExtState and reaper.SetExtState) then
    return false,"Persistent REAPER preferences are unavailable."
  end
  if not enable then
    -- An inert entry is safer than deleting any part of the user's script.
    reaper.SetExtState(DOCK_EXTSECTION,STARTUP_KEY,"0",true)
    if startup_enabled() then return false,"Could not disable automatic startup." end
    return true,"Automatic startup disabled. The current window remains open."
  end
  local name,err=current_named_action()
  if not name then return false,err end
  local ok,install_err,backup=ensure_startup_entry()
  if not ok then return false,install_err end
  reaper.SetExtState(DOCK_EXTSECTION,STARTUP_COMMAND_KEY,name,true)
  reaper.SetExtState(DOCK_EXTSECTION,STARTUP_KEY,"1",true)
  if not startup_enabled() or get_startup_setting(STARTUP_COMMAND_KEY)~=name then
    reaper.SetExtState(DOCK_EXTSECTION,STARTUP_KEY,"0",true)
    return false,"Could not save automatic startup preferences. Startup is disabled."
  end
  local message="Automatic startup enabled. REAPER will restore the last docking state when it next opens."
  if backup then message=message.."\nExisting startup script backed up to:\n"..backup end
  return true,message
end
local requested_startup

-- UI preferences use the existing ExtState namespace; the preset file format
-- and the Docker preferences are unchanged.
local MIN_FONT_SIZE, DEFAULT_FONT_SIZE, MAX_FONT_SIZE = 12, 16, 24
local function normalize_font_size(value)
  if not value or value~=value then return DEFAULT_FONT_SIZE end
  return math.max(MIN_FONT_SIZE,math.min(MAX_FONT_SIZE,math.floor(value+0.5)))
end
local font_size=normalize_font_size(get_dock_setting("font_size"))
local frame_font_size=font_size

-- ReaImGui 0.10 removed the size from CreateFont and added it to PushFont.
-- Detect the extension version rather than relying on REAPER's version.
local dynamic_fonts=false
if reaper.ImGui_GetVersion then
  local _,_,version=reaper.ImGui_GetVersion()
  local major,minor=tostring(version):match("^(%d+)%.(%d+)")
  major,minor=tonumber(major),tonumber(minor)
  dynamic_fonts=major~=nil and (major>0 or minor>=10)
end
local fonts={}
local function prepare_fonts(size)
  local key=dynamic_fonts and 0 or size
  if fonts[key] then return fonts[key] end
  local bold_flag=reaper.ImGui_FontFlags_Bold and reaper.ImGui_FontFlags_Bold() or 0
  local regular,bold
  if dynamic_fonts then
    regular=reaper.ImGui_CreateFont("sans-serif",0)
    bold=reaper.ImGui_CreateFont("sans-serif",bold_flag)
  else
    regular=reaper.ImGui_CreateFont("sans-serif",size,0)
    bold=reaper.ImGui_CreateFont("sans-serif",size,bold_flag)
  end
  reaper.ImGui_Attach(ctx,regular)
  reaper.ImGui_Attach(ctx,bold)
  fonts[key]={regular=regular,bold=bold}
  return fonts[key]
end
local frame_fonts
local function push_font(font,size)
  if dynamic_fonts then reaper.ImGui_PushFont(ctx,font,size or frame_font_size)
  else reaper.ImGui_PushFont(ctx,font) end
end
local function note(label)
  reaper.ImGui_TextWrapped(ctx,label)
end
local function wide_field(label)
  reaper.ImGui_TextWrapped(ctx,label)
  reaper.ImGui_SetNextItemWidth(ctx,-1)
end
local function set_font_size(value)
  font_size=normalize_font_size(value)
  save_dock_setting("font_size",font_size)
end

-- The five user colors are opaque RGB values (0xRRGGBB). ReaImGui's
-- ColorEdit3 uses RGB, while PushStyleColor expects 0xRRGGBBAA.
local display_definitions={
  {key="font",       label="Font color",            default=0xF6F7F9},
  {key="background", label="Background color",      default=0x20242A},
  {key="heading",    label="Section heading color", default=0xB9DFFF},
  {key="button",     label="Button color",          default=0x384A5F},
  {key="input",      label="Input field color",     default=0x343C46}
}
local display_colors, display_defaults={},{}
local function parse_rgb(value)
  if type(value)~="string" then return nil end
  local hex=value:match("^#?(%x%x%x%x%x%x)$")
  return hex and tonumber(hex,16) or nil
end
local function rgb_hex(rgb)
  return string.format("#%06X",rgb)
end
local function rgba(rgb)
  return (rgb << 8) | 0xFF
end
for _,def in ipairs(display_definitions) do
  display_defaults[def.key]=def.default
  local saved=reaper.GetExtState and reaper.GetExtState(DOCK_EXTSECTION,"display_color_"..def.key)
  display_colors[def.key]=parse_rgb(saved) or def.default
end
local display_expanded=get_dock_setting("display_expanded")==1
-- Absence of a saved preference means the header is enabled.
local show_header=get_dock_setting("display_show_header")~=0
local function set_show_header(value)
  show_header=not not value
  save_dock_setting("display_show_header",show_header and 1 or 0)
end
local function set_display_color(key,rgb)
  local integer=math.tointeger(rgb)
  if display_defaults[key]==nil or not integer or integer<0 or integer>0xFFFFFF then return end
  if display_colors[key]~=integer then
    display_colors[key]=integer
    save_dock_setting("display_color_"..key,rgb_hex(integer))
  end
end
local function set_display_expanded(expanded)
  if expanded~=display_expanded then
    display_expanded=expanded
    save_dock_setting("display_expanded",expanded and 1 or 0)
  end
end
local function reset_display()
  set_font_size(DEFAULT_FONT_SIZE)
  set_show_header(true)
  for _,def in ipairs(display_definitions) do
    -- Write every default even after loading an invalid stored value.
    display_colors[def.key]=def.default
    save_dock_setting("display_color_"..def.key,rgb_hex(def.default))
  end
  -- Deliberately retain panel visibility, Docker, startup and preset settings.
end

local function rgb_channels(color)
  return (color >> 16)&255,(color >> 8)&255,color&255
end
local function rgb_mix(a,b,amount)
  local ar,ag,ab=rgb_channels(a)
  local br,bg,bb=rgb_channels(b)
  local function mix(x,y) return math.floor(x+(y-x)*amount+0.5) end
  return (mix(ar,br)<<16)|(mix(ag,bg)<<8)|mix(ab,bb)
end
local function luminance(rgb)
  local r,g,b=rgb_channels(rgb)
  local function linear(c)
    c=c/255
    return c<=0.04045 and c/12.92 or ((c+0.055)/1.055)^2.4
  end
  return 0.2126*linear(r)+0.7152*linear(g)+0.0722*linear(b)
end
local function contrast(a,b)
  local l1,l2=luminance(a),luminance(b)
  return (math.max(l1,l2)+0.05)/(math.min(l1,l2)+0.05)
end
local function readable_text(preferred,surface)
  if contrast(preferred,surface)>=4.5 then return preferred end
  return contrast(0xFFFFFF,surface)>=contrast(0x000000,surface) and 0xFFFFFF or 0x000000
end
local function variant(key,original,amount,opposite)
  local chosen=display_colors[key]
  if chosen==display_defaults[key] then return original end
  -- Derive companion shades towards the opposite lightness so bright as
  -- well as dark themes have distinct hover and active states.
  local lighter=luminance(chosen)<0.35
  if opposite then lighter=not lighter end
  return rgb_mix(chosen,lighter and 0xFFFFFF or 0x000000,amount)
end
local function build_palette()
  return {
    Text=display_colors.font,
    TextDisabled=display_colors.font==display_defaults.font and display_colors.background==display_defaults.background
      and 0xC8D0DB or rgb_mix(display_colors.font,display_colors.background,0.18),
    WindowBg=display_colors.background,
    ChildBg=variant("background",0x181C21,0.08,true),
    PopupBg=variant("background",0x252A31,0.06,false),
    FrameBg=display_colors.input,
    FrameBgHovered=variant("input",0x435366,0.12,false),
    FrameBgActive=variant("input",0x465F79,0.22,false),
    Button=display_colors.button,
    ButtonHovered=variant("button",0x49637E,0.14,false),
    ButtonActive=variant("button",0x355E87,0.22,false),
    Header=variant("button",0x3D5875,0.10,false),
    HeaderHovered=variant("button",0x4A6683,0.20,false),
    HeaderActive=variant("button",0x396A99,0.28,false),
    Border=variant("background",0x657381,0.36,false),
    Separator=variant("background",0x657381,0.36,false),
    CheckMark=readable_text(0xB9DFFF,display_colors.input),
    SliderGrab=readable_text(0xA1C7EC,display_colors.input),
    SliderGrabActive=readable_text(0xD5EBFF,display_colors.input),
    TitleBg=variant("background",0x171B20,0.09,true),
    TitleBgActive=variant("background",0x283641,0.14,false),
    -- Not an ImGui style slot; used by our section-heading helper.
    SectionHeading=display_colors.heading
  }
end
local frame_palette=build_palette()
local ui_color_slots={
  "Text","TextDisabled","WindowBg","ChildBg","PopupBg",
  "FrameBg","FrameBgHovered","FrameBgActive","Button","ButtonHovered","ButtonActive",
  "Header","HeaderHovered","HeaderActive","Border","Separator",
  "CheckMark","SliderGrab","SliderGrabActive","TitleBg","TitleBgActive"
}
local function push_color(slot,rgb)
  local constant=reaper["ImGui_Col_"..slot]
  if not constant then return 0 end
  reaper.ImGui_PushStyleColor(ctx,constant(),rgba(rgb))
  return 1
end
local function push_colors(entries)
  local count=0
  for _,entry in ipairs(entries) do count=count+push_color(entry[1],entry[2]) end
  return count
end
local function pop_colors(count)
  if count>0 then reaper.ImGui_PopStyleColor(ctx,count) end
end
local function push_ui_style()
  frame_palette=build_palette()
  local count=0
  for _,slot in ipairs(ui_color_slots) do
    count=count+push_color(slot,frame_palette[slot])
  end
  local scale=frame_font_size/16
  reaper.ImGui_PushStyleVar(ctx,reaper.ImGui_StyleVar_WindowPadding(),12*scale,10*scale)
  reaper.ImGui_PushStyleVar(ctx,reaper.ImGui_StyleVar_ItemSpacing(),9*scale,7*scale)
  reaper.ImGui_PushStyleVar(ctx,reaper.ImGui_StyleVar_FramePadding(),8*scale,5*scale)
  return count
end

-- The panel is itself the recovery surface. Its heading and reset controls
-- must remain readable even when the chosen theme has zero contrast.
local function safe_panel_label(label)
  local count=push_color("Text",readable_text(frame_palette.Text,frame_palette.WindowBg))
  reaper.ImGui_TextWrapped(ctx,label)
  pop_colors(count)
end
local function safe_controls()
  -- Prefer the user's chosen colors as long as the editor text is readable
  -- on both its idle and interactive surfaces. Otherwise use the original
  -- dark editor colors locally, without changing a saved preference.
  local p=frame_palette
  local text_color=readable_text(p.Text,p.FrameBg)
  if contrast(text_color,p.FrameBgHovered)<4.5 or contrast(text_color,p.FrameBgActive)<4.5
      or contrast(text_color,p.PopupBg)<4.5 then
    return push_colors({
      {"Text",0xF6F7F9},{"FrameBg",0x343C46},{"FrameBgHovered",0x435366},
      {"FrameBgActive",0x465F79},{"PopupBg",0x252A31}
    })
  end
  return push_color("Text",text_color)
end
local function theme_reset_button(label)
  -- Fixed recovery styling, scoped exclusively to these controls.
  local count=push_colors({{"Text",0xF6F7F9},{"Button",0x384A5F},
    {"ButtonHovered",0x49637E},{"ButtonActive",0x355E87}})
  local clicked=reaper.ImGui_Button(ctx,label)
  pop_colors(count)
  return clicked
end
local function draw_readability_controls()
  local header_count=push_colors({{"Text",0xF6F7F9},{"Header",0x384A5F},
    {"HeaderHovered",0x49637E},{"HeaderActive",0x355E87}})
  push_font(frame_fonts.bold)
  reaper.ImGui_SetNextItemOpen(ctx,display_expanded)
  local expanded=reaper.ImGui_CollapsingHeader(ctx,"Display Preferences")
  reaper.ImGui_PopFont(ctx)
  pop_colors(header_count)
  set_display_expanded(expanded)
  if expanded then
    safe_panel_label("Text size (12–24)")
    local editor_count=safe_controls()
    reaper.ImGui_SetNextItemWidth(ctx,-1)
    local changed,value=reaper.ImGui_SliderInt(ctx,"##font_size",font_size,
      MIN_FONT_SIZE,MAX_FONT_SIZE,"%d")
    pop_colors(editor_count)
    if changed then set_font_size(value) end

    local checkbox_colors=push_color("Text",readable_text(frame_palette.Text,frame_palette.WindowBg))
    local header_changed,header_value=reaper.ImGui_Checkbox(ctx,"Show Header",show_header)
    pop_colors(checkbox_colors)
    if header_changed then set_show_header(header_value) end

    safe_panel_label("Click a color swatch to open its picker, or enter a hex value.")
    -- Force hexadecimal input with RGB storage. The swatch opens the native
    -- ReaImGui color picker (hue/saturation/value and numeric color entry).
    local flags=reaper.ImGui_ColorEditFlags_DisplayHex()
    if reaper.ImGui_ColorEditFlags_InputRGB then flags=flags | reaper.ImGui_ColorEditFlags_InputRGB() end
    if reaper.ImGui_ColorEditFlags_Uint8 then flags=flags | reaper.ImGui_ColorEditFlags_Uint8() end
    for _,def in ipairs(display_definitions) do
      safe_panel_label(def.label)
      local count=safe_controls()
      reaper.ImGui_SetNextItemWidth(ctx,-1)
      local edited,rgb=reaper.ImGui_ColorEdit3(ctx,"##display_color_"..def.key,display_colors[def.key],flags)
      pop_colors(count)
      if edited then set_display_color(def.key,rgb) end
    end
    if contrast(frame_palette.Text,frame_palette.WindowBg)<4.5
        or contrast(frame_palette.Text,frame_palette.Button)<4.5
        or contrast(frame_palette.Text,frame_palette.FrameBg)<4.5
        or contrast(frame_palette.SectionHeading,frame_palette.WindowBg)<4.5 then
      safe_panel_label("Some selected colors may be difficult to read. Use Reset Display Defaults to return to the original colors.")
    end
    if theme_reset_button("Reset text size") then set_font_size(DEFAULT_FONT_SIZE) end
    if theme_reset_button("Reset Display Defaults") then reset_display() end
  end
  reaper.ImGui_Separator(ctx)
end

-- Each section is independent, including the selected-rule editor. Save
-- the expansion state globally, without changing assignments or presets.
-- Existing installations start with all five sections expanded.
local section_expanded={}
for _,key in ipairs({"source","rules","edit_rule","presets","preview"}) do
  section_expanded[key]=get_dock_setting("section_"..key.."_expanded")~=0
end
local function set_section_expanded(key,expanded)
  if expanded~=section_expanded[key] then
    section_expanded[key]=expanded
    save_dock_setting("section_"..key.."_expanded",expanded and 1 or 0)
  end
end
local function section_open(key,label)
  -- Keep the section-heading color preference and ensure the text remains
  -- legible against the selected header surface.
  local count=push_color("Text",readable_text(frame_palette.SectionHeading,frame_palette.Header))
  push_font(frame_fonts.bold)
  reaper.ImGui_SetNextItemOpen(ctx,section_expanded[key])
  local expanded=reaper.ImGui_CollapsingHeader(ctx,label)
  reaper.ImGui_PopFont(ctx)
  pop_colors(count)
  set_section_expanded(key,expanded)
  return expanded
end

-- Original eowLabs brand artwork, supplied by the author. Embedded as PNG
-- data (base64) at 3x the normal display size for crisp high-DPI rendering.
-- The wordmark's transparent margins are trimmed; its artwork is unchanged.
local header_assets={
  owl={width=324,height=324,data=[=[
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
9yn3JYfaQvLTTz/x5ZdfzgUFBd1qv9fr5aFDh/LEiRP5j3/8I5911lly0kknySGHHMLjxo3jgoICsbYBdlmys7PlvPPOk2+//ZZj1iYjO2miS3xJ
yDEp4RuGwWvWrJFHHnlERo4c2UGlji2RcT3qqKOksbExOmjPPvtsnBvOZlOZCdK3b5r89S+F8uvsQgnXeFiqNJEKzXSdKY8PvBB1kk4MxJAYx7Ci
G8mgEksVJBjIkH/+o0i8Hk0UIMpqIxSJ0lSj06Wft8suxZTmtdcNt3X8Cb0zio0AkIkTJ0p1oDo6sd98803xer0p19UAM5/KPffcI1YU7KjxIglp
JJOqkpFIHNra2nj69Oly4IEHJkaf6Uwi2mgjlVJKxo8fz++//36ckSaypZA5NrhOp1F0JFWfVq5cKVdffbVkZ2d3+kPj9Xrl7bffjp7n9/vZirvY
mWGry7w0FLNGOHCAW/58Wb7M/rpIwv5My6maTCKsVHFBFyJEKBXta4WGtQul3e0mJqR/OyGmCt3VHr2mCiJ+ktaqTLnv3/0kI9MhBDJjG1qESIqC
yqFuyS/Jdmbk2DtRtnWUApiFXkB8yYqu6/Lkk09GJ19DQwNPmjQppQM0LPX6yy+/5BhjRmdSEm9giTunsrKSr7zySt7QYK6Jbe/s+7S0NL7gggtk
7Zq1qSS/DZF2Uy4NiBUp5+2335ZddtmlU1I86qijuKmpKXrtJ554oju5rJOoxO2qp8tBMnrndLn9liL59ftiCVd5RKotv8FKJVJpheOKkFWSsP1G
4la8ziVETkGEcYTY6s+U/9xdJhkZDonshEFUOkRI09XdSqM0pZIvP5aUOuOKjV6ImIXg69H9HB9bvYwePVrWrVsXnbXvvPNOXPAGJJDKAQccwL/9
9ltEjewqBiEzM9fV1fHKlSt52bJlvHzZcl6xYgVXVVV1iG+YihSDwaDce++97PP5NpoQk+1UASDp6enyz3/+U5qbm6MN7ozwQqEQ+/1+XrlyJS9d
upSXLFnCy5Yt44qKirhUrKmk4Uj9v/76K0+cOFGQPBeLZGZm8ieffBI9d926dR0SeHXvuSHxpjtk4sR0efShQln+W54Ygcz23SSx4fgrVRwhGpUp
XWjiSTAxsGtFJ0FdE0pbRabcd28fych0thNhu0rPmq6e9KS7M3WnA/sdmoGRe3gxapwHRWXpGLlHDrxeb26aVx+bk+/MTM/UsO/+w3p66sfBtjJb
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
]=]},
  wordmark={width=498,height=70,data=[=[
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
H7Q6x9fW2ZvtAAAAAElFTkSuQmCC
]=]}
}
local header_images,header_images_prepared={},false
local header_fonts={}
local frame_header_font,frame_header_size
local function decode_png(data)
  local alphabet="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  local lookup={}
  for i=1,#alphabet do lookup[alphabet:byte(i)]=i-1 end
  data=data:gsub("%s","")
  assert(#data>0 and #data%4==0,"Invalid embedded image")
  local out={}
  for i=1,#data,4 do
    local a,b,c,d=data:byte(i,i+3)
    local x,y=lookup[a],lookup[b]
    assert(x and y and (lookup[c] or c==61) and (lookup[d] or d==61),
      "Invalid embedded image")
    local n=(x<<18)|(y<<12)|((lookup[c] or 0)<<6)|(lookup[d] or 0)
    local v=string.char((n>>16)&255)
    if c~=61 then v=v..string.char((n>>8)&255) end
    if d~=61 then v=v..string.char(n&255) end
    out[#out+1]=v
  end
  return table.concat(out)
end
local function prepare_header_resources()
  -- Attach images and (for ReaImGui 0.9) sized fonts before the ImGui frame.
  frame_header_size=math.floor(frame_font_size*1.5+0.5)
  if dynamic_fonts then
    frame_header_font=frame_fonts.bold
  else
    if not header_fonts[frame_header_size] then
      local bold_flag=reaper.ImGui_FontFlags_Bold and reaper.ImGui_FontFlags_Bold() or 0
      local font=reaper.ImGui_CreateFont("sans-serif",frame_header_size,bold_flag)
      reaper.ImGui_Attach(ctx,font)
      header_fonts[frame_header_size]=font
    end
    frame_header_font=header_fonts[frame_header_size]
  end
  if header_images_prepared then return end
  header_images_prepared=true
  if not (reaper.ImGui_CreateImageFromMem and reaper.ImGui_Image) then return end
  -- Failure to load either image is nonfatal. Retain the textual branding.
  for key,asset in pairs(header_assets) do
    local ok,img=pcall(function()
      local image=reaper.ImGui_CreateImageFromMem(decode_png(asset.data))
      if image then reaper.ImGui_Attach(ctx,image) end
      return image
    end)
    if ok then header_images[key]=img end
  end
end

-- Measure before drawing so each header column has the same vertical
-- center. Use window-local cursor positions, not SameLine after the
-- wordmark (which anchors the metadata to the wordmark's lower row).
local function header_measure(text,available_width)
  local w,h=reaper.ImGui_CalcTextSize(ctx,text)
  if available_width and w>available_width then
    -- ReaImGui CalcTextSize's raw Lua binding has two output placeholders
    -- before the optional hide-hash and wrap-width arguments.
    local _,wrapped_h=reaper.ImGui_CalcTextSize(ctx,text,nil,nil,false,available_width)
    h=math.max(h,wrapped_h)
  end
  return w,h
end

local function draw_title_header()
  if not show_header then return end
  local r=reaper
  local scale=frame_font_size/16
  local avail=math.max(1,(r.ImGui_GetContentRegionAvail(ctx)))
  local origin_x,origin_y=r.ImGui_GetCursorPos(ctx)
  local right=origin_x+avail
  local gap=9*scale
  local row_gap=7*scale
  local title="Tracks to Folders"
  local metadata={"v"..SCRIPT_VERSION,SCRIPT_DATE,SCRIPT_EMAIL}
  local metadata_sizes={}
  local metadata_width,metadata_height=0,0
  for i,line in ipairs(metadata) do
    local w,h=header_measure(line,math.max(1,avail-1))
    metadata_sizes[i]={w=w,h=h}
    metadata_width=math.max(metadata_width,w)
    metadata_height=metadata_height+h
  end
  metadata_height=metadata_height+row_gap*(#metadata-1)

  local logo=header_images.owl
  local wordmark=header_images.wordmark
  local logo_size=logo and math.min(108*scale,avail*0.32) or 0
  local logo_inline=logo and avail>=245*scale
  if logo and not logo_inline then logo_size=math.min(84*scale,avail) end
  local brand_x=origin_x+(logo_inline and logo_size+gap or 0)
  local brand_space=math.max(1,right-brand_x)
  local text_brand_width,text_brand_height=header_measure("eowLABS",brand_space)
  local preferred_word_width=wordmark and 166*scale or text_brand_width

  push_font(frame_header_font,frame_header_size)
  local title_width,title_height=header_measure(title)
  r.ImGui_PopFont(ctx)

  -- Three columns only if their full contents fit without overlapping.
  -- On a narrow Docker, keep the branding row and put the metadata beneath
  -- it, right aligned to the full window width. The logo and branding
  -- still share a vertical center whenever they can fit side by side.
  local metadata_inline=(not logo or logo_inline)
    and math.max(title_width,preferred_word_width)+gap+metadata_width+1<=brand_space
  if metadata_inline then
    brand_space=math.max(1,brand_space-gap-metadata_width-1)
  end
  local word_width=math.min(166*scale,brand_space)
  local word_height=word_width*header_assets.wordmark.height/header_assets.wordmark.width
  if not wordmark then
    text_brand_width,text_brand_height=header_measure("eowLABS",brand_space)
  end
  push_font(frame_header_font,frame_header_size)
  title_width,title_height=header_measure(title,brand_space)
  r.ImGui_PopFont(ctx)
  local brand_height=title_height+row_gap+(wordmark and word_height or text_brand_height)
  local branding_row_height=math.max(logo_inline and logo_size or 0,brand_height)
  local logo_y,brand_y,metadata_y,total_height

  if metadata_inline then
    total_height=math.max(branding_row_height,metadata_height)
    logo_y=origin_y+(total_height-logo_size)/2
    brand_y=origin_y+(total_height-brand_height)/2
    metadata_y=origin_y+(total_height-metadata_height)/2
  else
    local first_row_y=origin_y
    if logo and not logo_inline then
      logo_y=origin_y
      first_row_y=origin_y+logo_size+row_gap
    else
      logo_y=first_row_y+(branding_row_height-logo_size)/2
    end
    brand_y=first_row_y+(branding_row_height-brand_height)/2
    metadata_y=first_row_y+branding_row_height+row_gap
    total_height=metadata_y+metadata_height-origin_y
  end

  -- Reserve the entire measured rectangle as one ImGui group. Drawing each
  -- item at an explicit position inside this rectangle keeps the separator
  -- below the tallest column and avoids baseline-dependent alignment.
  r.ImGui_BeginGroup(ctx)
  r.ImGui_Dummy(ctx,avail,total_height)
  if logo then
    r.ImGui_SetCursorPos(ctx,origin_x,logo_y)
    r.ImGui_Image(ctx,logo,logo_size,logo_size)
  end
  r.ImGui_SetCursorPos(ctx,brand_x,brand_y)
  local count=push_color("Text",frame_palette.SectionHeading)
  push_font(frame_header_font,frame_header_size)
  r.ImGui_TextWrapped(ctx,title)
  r.ImGui_PopFont(ctx)
  pop_colors(count)
  r.ImGui_SetCursorPos(ctx,brand_x,brand_y+title_height+row_gap)
  if wordmark then
    r.ImGui_Image(ctx,wordmark,word_width,word_height)
  else
    r.ImGui_TextWrapped(ctx,"eowLABS")
  end
  local y=metadata_y
  for i,line in ipairs(metadata) do
    local size=metadata_sizes[i]
    -- Fonts that are too large for the dock use the normal full-width
    -- wrapping behavior; individual fitting lines remain right justified.
    r.ImGui_SetCursorPos(ctx,math.max(origin_x,right-size.w-1),y)
    r.ImGui_TextWrapped(ctx,line)
    y=y+size.h+row_gap
  end
  r.ImGui_EndGroup(ctx)
  r.ImGui_Separator(ctx)
end

local function default_docker()
  if reaper.DockGetPosition then
    for i=0,15 do if reaper.DockGetPosition(i)==0 then return ~i end end
  end
  return -1
end
local last_docker = get_dock_setting("last_docker")
if not valid_docker(last_docker) then last_docker=default_docker() end
local saved_dock = get_dock_setting("dock_state")
if not valid_docker(saved_dock) and saved_dock~=0 then saved_dock=nil end
local requested_dock = docking_supported and saved_dock or nil

-- A native startup launch is distinct from manually running the action.
-- Ask ImGui not to focus the docked window as it appears. If the optional
-- js_ReaScriptAPI extension is available, additionally preserve a uniquely
-- identifiable previously visible native tab in the same Docker.
local startup_launch=consume_startup_dispatch()
local startup_dock_index=startup_launch and docking_supported and valid_docker(saved_dock) and ~saved_dock or nil
local startup_frames=0
local startup_target
local startup_focus_done=false
local native_tab_api=reaper.GetMainHwnd and reaper.DockIsChildOfDock and reaper.DockWindowActivate
  and reaper.JS_Window_ListAllChild and reaper.JS_Window_HandleFromAddress
  and reaper.JS_Window_IsWindow and reaper.JS_Window_IsVisible
  and reaper.JS_Window_GetParent and reaper.JS_Window_GetTitle
local function is_organizer_title(title)
  return title==SCRIPT_TITLE or title:sub(1,#SCRIPT_TITLE+2)==SCRIPT_TITLE.." v"
end
local function is_docker_container(hwnd,title)
  if title=="Docker" or title=="REAPER_dock" then return true end
  if reaper.JS_Window_GetClassName then
    local class=reaper.JS_Window_GetClassName(hwnd)
    if type(class)=="string" and class:match("^REAPER_dock") then return true end
  end
  return false
end
local function docker_tabs(index)
  -- Never guess a tab from its position, a cached HWND, or a native command
  -- ID. Only inspect current main-window descendants in the exact Docker.
  local main=reaper.GetMainHwnd()
  if not main or not reaper.JS_Window_IsWindow(main) then return {} end
  local count,addresses=reaper.JS_Window_ListAllChild(main)
  if not count or count<=0 or type(addresses)~="string" then return {} end
  local tabs,seen={},{}
  for address in addresses:gmatch("[^,]+") do
    local n=tonumber(address)
    local hwnd=n and reaper.JS_Window_HandleFromAddress(n)
    if hwnd and not seen[hwnd] and reaper.JS_Window_IsWindow(hwnd)
        and reaper.DockIsChildOfDock(hwnd)==index then
      seen[hwnd]=true
      local parent=reaper.JS_Window_GetParent(hwnd)
      -- Ignore nested controls: retain the outermost window belonging to
      -- the Docker, not buttons, list views or other descendants of a tab.
      local parent_matches=parent and reaper.JS_Window_IsWindow(parent)
        and reaper.DockIsChildOfDock(parent)==index
        and not is_docker_container(parent,reaper.JS_Window_GetTitle(parent))
      local title=reaper.JS_Window_GetTitle(hwnd)
      if not parent_matches and type(title)=="string" and title~=""
          and not is_docker_container(hwnd,title) then
        tabs[#tabs+1]={hwnd=hwnd,title=title,parent=parent,
          visible=reaper.JS_Window_IsVisible(hwnd)}
      end
    end
  end
  return tabs
end
local function capture_startup_tab()
  local previous
  for _,tab in ipairs(docker_tabs(startup_dock_index)) do
    if tab.visible and not is_organizer_title(tab.title) then
      if previous then return nil end -- ambiguous: do not activate anything
      previous=tab
    end
  end
  return previous
end
local function restore_startup_tab()
  if not startup_target then return true end
  local r,old=reaper,startup_target
  if not r.JS_Window_IsWindow(old.hwnd) or r.DockIsChildOfDock(old.hwnd)~=startup_dock_index
      or r.JS_Window_GetTitle(old.hwnd)~=old.title or r.JS_Window_GetParent(old.hwnd)~=old.parent then
    return true -- changed/destroyed/reparented: never reuse a stale handle
  end
  local organizer_present=false
  local visible_count,visible_organizer=0,false
  for _,tab in ipairs(docker_tabs(startup_dock_index)) do
    local organizer=is_organizer_title(tab.title)
    if organizer then organizer_present=true end
    if tab.visible then
      visible_count=visible_count+1
      visible_organizer=organizer
    end
  end
  if not organizer_present then return false end -- backend may attach next frame
  if r.JS_Window_IsVisible(old.hwnd) then return true end -- already preserved
  -- Only repair a verified focus steal. If the user or REAPER selected a
  -- different tab, don't override it. Do this at most once.
  if visible_count==1 and visible_organizer then
    if r.JS_Window_IsWindow(old.hwnd) and r.DockIsChildOfDock(old.hwnd)==startup_dock_index then
      r.DockWindowActivate(old.hwnd)
    end
  end
  return true
end
local function startup_window_flags()
  if startup_dock_index==nil then return 0 end
  startup_frames=startup_frames+1
  -- Capture before the first ImGui_Begin, which creates the native tab.
  -- On later frames, give the native host a few defer cycles to attach.
  if native_tab_api and not startup_focus_done then
    if startup_frames==1 then
      local ok,tab=pcall(capture_startup_tab)
      if ok then startup_target=tab end
      if not startup_target then startup_focus_done=true end
    elseif startup_frames<=6 then
      local ok,finished=pcall(restore_startup_tab)
      if not ok or finished then startup_focus_done=true; startup_target=nil end
    else
      startup_focus_done=true; startup_target=nil
    end
  end
  -- No permanent focus restriction: after startup, selecting or docking
  -- the window manually works just as it did before.
  if startup_frames<=6 and reaper.ImGui_WindowFlags_NoFocusOnAppearing then
    return reaper.ImGui_WindowFlags_NoFocusOnAppearing()
  end
  if startup_frames>6 then startup_dock_index=nil end
  return 0
end


local function apply_dock_request()
  -- SetNextWindowDockID must be issued before Begin, never while drawing.
  if docking_supported and requested_dock~=nil then
    reaper.ImGui_SetNextWindowDockID(ctx,requested_dock)
    requested_dock=nil
  end
end

local function docker_label(id)
  local index=~id
  local position=reaper.DockGetPosition and docker_positions[reaper.DockGetPosition(index)]
  return "Docker "..(index+1)..(position and " ("..position..")" or "")
end

-- In a narrow side docker, stack the buttons instead of clipping the row.
local function same_line_if_wide()
  if not reaper.ImGui_GetWindowWidth or reaper.ImGui_GetWindowWidth(ctx)>=580*frame_font_size/14 then
    reaper.ImGui_SameLine(ctx)
  end
end

local function draw_dock_controls()
  if not docking_supported then
    note("Docking requires a newer ReaImGui version.")
    return
  end
  local actual=reaper.ImGui_GetWindowDockID(ctx)
  if valid_docker(actual) and actual~=last_docker then
    last_docker=actual
    save_dock_setting("last_docker",last_docker)
  end
  if (actual==0 or valid_docker(actual)) and actual~=saved_dock then
    saved_dock=actual
    save_dock_setting("dock_state",saved_dock)
  end

  if reaper.ImGui_Button(ctx,actual~=0 and "Undock" or "Dock") then
    requested_dock=actual~=0 and 0 or last_docker
  end
  same_line_if_wide()
  reaper.ImGui_SetNextItemWidth(ctx,-1)
  if reaper.ImGui_BeginCombo(ctx,"##docker_target",docker_label(last_docker)) then
    for i=0,15 do
      local id=~i
      if reaper.ImGui_Selectable(ctx,docker_label(id),last_docker==id) then
        last_docker=id
        save_dock_setting("last_docker",id)
        -- When already docked, selecting a different Docker moves the tab.
        if actual~=0 then requested_dock=id end
      end
      if last_docker==id then reaper.ImGui_SetItemDefaultFocus(ctx) end
    end
    reaper.ImGui_EndCombo(ctx)
  end
  reaper.ImGui_Separator(ctx)
end

local function draw_startup_controls()
  local enabled=startup_enabled()
  local changed,value=reaper.ImGui_Checkbox(ctx,"Launch at REAPER startup",enabled)
  if changed then requested_startup=value end
  if enabled then
    local action=current_named_action()
    if action and get_startup_setting(STARTUP_COMMAND_KEY)~=action then
      note("Startup points to a different script action. Turn it off and on to use this version.")
    else
      note("Restores the last docking state without requesting tab focus on startup.")
    end
  else
    note("Optional: install a managed REAPER startup entry.")
  end
  reaper.ImGui_Separator(ctx)
end

local function trim(s)
  return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function console(msg)
  reaper.ShowConsoleMsg(tostring(msg or "") .. "\n")
end

local function ensure_preset_dir()
  reaper.RecursiveCreateDirectory(PRESET_DIR, 0)
end

local function sanitize_filename(name)
  name = trim(name)
  name = name:gsub("[/\\:*?\"<>|]", "_")
  name = name:gsub("%.+$", "")
  return name
end

local function encode_field(s)
  return (tostring(s or ""):gsub("%%", "%%25")
                         :gsub("\t", "%%09")
                         :gsub("\r", "%%0D")
                         :gsub("\n", "%%0A"))
end

local function decode_field(s)
  return (s:gsub("%%0A", "\n")
           :gsub("%%0D", "\r")
           :gsub("%%09", "\t")
           :gsub("%%25", "%%"))
end

local function refresh_presets()
  ensure_preset_dir()
  preset_names = {}
  local i = 0
  while true do
    local filename = reaper.EnumerateFiles(PRESET_DIR, i)
    if not filename then break end
    if filename:lower():match("%.towpreset$") then
      preset_names[#preset_names + 1] = filename:gsub("%.towpreset$", "")
    end
    i = i + 1
  end
  table.sort(preset_names, function(a, b) return a:lower() < b:lower() end)
  local found = false
  for _, name in ipairs(preset_names) do
    if name == selected_preset then found = true break end
  end
  if not found then selected_preset = preset_names[1] or "" end
end

local function save_preset(name)
  name = sanitize_filename(name)
  if name == "" then
    status, status_is_error = "Enter a name for the preset.", true
    return
  end
  ensure_preset_dir()
  local path = PRESET_DIR .. "/" .. name .. ".towpreset"
  local existing = io.open(path, "r")
  if existing then
    existing:close()
    if reaper.ShowMessageBox("Replace preset '"..name.."'?", SCRIPT_TITLE, 4) ~= 6 then return end
  end
  local file, err = io.open(path, "w")
  if not file then
    status, status_is_error = "Could not save preset: " .. tostring(err), true
    return
  end
  file:write("REAPER_TRACK_ORGANIZER_PRESET\t1\n")
  for _, rule in ipairs(rules) do
    file:write(encode_field(rule.mode), "\t", encode_field(rule.pattern), "\t",
               encode_field(rule.folder), "\n")
  end
  file:close()
  selected_preset = name
  refresh_presets()
  selected_preset = name
  status, status_is_error = "Saved global preset: " .. name, false
end

local function load_preset(name)
  if not name or name == "" then
    status, status_is_error = "Select a preset to load.", true
    return
  end
  local file, err = io.open(PRESET_DIR .. "/" .. name .. ".towpreset", "r")
  if not file then
    status, status_is_error = "Could not open preset: " .. tostring(err), true
    return
  end
  if file:read("*l") ~= "REAPER_TRACK_ORGANIZER_PRESET\t1" then
    file:close()
    status, status_is_error = "Unknown or unsupported preset format.", true
    return
  end
  local loaded = {}
  for line in file:lines() do
    local mode, pattern, folder = line:match("^([^\t]*)\t([^\t]*)\t(.*)$")
    if mode and pattern and folder then
      mode, pattern, folder = decode_field(mode), decode_field(pattern), decode_field(folder)
      if mode == "Wildcard" or mode == "Lua pattern" then
        loaded[#loaded + 1] = { mode = mode, pattern = pattern, folder = folder }
      end
    end
  end
  file:close()
  rules = loaded
  selected_rule = (#rules > 0) and 1 or 0
  selected_preset = name
  preset_name_input = name
  pending_plan = nil
  status, status_is_error = "Loaded preset: " .. name, false
end

local function delete_preset(name)
  if not name or name == "" then return end
  if reaper.ShowMessageBox("Delete global preset '"..name.."'?", SCRIPT_TITLE,4) ~= 6 then return end
  local ok, err = os.remove(PRESET_DIR .. "/" .. name .. ".towpreset")
  if ok then
    selected_preset = ""
    refresh_presets()
    status, status_is_error = "Deleted global preset: " .. name, false
  else
    status, status_is_error = "Could not delete preset: " .. tostring(err), true
  end
end

local function add_rule()
  rules[#rules + 1] = { mode = "Wildcard", pattern = "", folder = "" }
  selected_rule = #rules
end

local function move_rule_up(index)
  if index > 1 then
    rules[index], rules[index - 1] = rules[index - 1], rules[index]
    selected_rule = index - 1
  end
end

local function move_rule_down(index)
  if index < #rules then
    rules[index], rules[index + 1] = rules[index + 1], rules[index]
    selected_rule = index + 1
  end
end

local function remove_rule(index)
  table.remove(rules, index)
  selected_rule = (#rules == 0) and 0 or math.max(1, math.min(index, #rules))
end

-- Convert simple wildcard syntax to a Lua pattern. '*' means any sequence;
-- '?' means any single character. All other Lua pattern metacharacters are escaped.
local function wildcard_to_pattern(wildcard)
  local out = { "^" }
  local magic = {
    ["("] = true, [")"] = true, ["."] = true, ["%"] = true,
    ["+"] = true, ["-"] = true, ["["] = true, ["]"] = true,
    ["^"] = true, ["$"] = true,
  }
  for i = 1, #wildcard do
    local ch = wildcard:sub(i, i)
    if ch == "*" then
      out[#out + 1] = ".*"
    elseif ch == "?" then
      out[#out + 1] = "."
    elseif magic[ch] then
      out[#out + 1] = "%" .. ch
    else
      out[#out + 1] = ch
    end
  end
  out[#out + 1] = "$"
  return table.concat(out)
end

-- Movement engine: no REAPER changes until a valid plan has been confirmed.
local function get_track_name(track)
  local _, name = reaper.GetSetMediaTrackInfo_String(track, "P_NAME", "", false)
  return name or ""
end

-- Match literal ASCII letters irrespective of case while preserving Lua
-- character classes (%D, %S, %u, etc.), captures and pattern syntax.
local function fold_pattern(p)
  local out, i = {}, 1
  local function letter(c) return c:match("^[A-Za-z]$") ~= nil end
  local function set_at(pos)
    local b = {"["}
    local j = pos + 1
    if p:sub(j,j) == "^" then b[#b+1] = "^"; j = j+1 end
    if p:sub(j,j) == "]" then b[#b+1] = "]"; j = j+1 end
    while j <= #p and p:sub(j,j) ~= "]" do
      local c, nxt, last = p:sub(j,j), p:sub(j+1,j+1), p:sub(j+2,j+2)
      if c == "%" then
        b[#b+1] = p:sub(j,j+1); j = j+2
      elseif nxt == "-" and last ~= "" and last ~= "]" then
        b[#b+1] = c..nxt..last
        if letter(c) and letter(last) then
          b[#b+1] = c:lower().."-"..last:lower()
          b[#b+1] = c:upper().."-"..last:upper()
        end
        j = j+3
      else
        b[#b+1] = c
        if letter(c) then b[#b+1] = c == c:lower() and c:upper() or c:lower() end
        j = j+1
      end
    end
    if j > #p then error("unclosed character set") end
    b[#b+1] = "]"
    return table.concat(b), j+1
  end
  while i <= #p do
    local c = p:sub(i,i)
    if c == "%" then
      local d = p:sub(i+1,i+1)
      if d == "" then error("trailing %") end
      if d == "b" then
        if i+3 > #p then error("incomplete %b") end
        out[#out+1] = p:sub(i,i+3); i = i+4
      else
        out[#out+1] = c..d; i = i+2
      end
    elseif c == "[" then
      local s; s, i = set_at(i); out[#out+1] = s
    elseif letter(c) then
      out[#out+1] = "["..c:lower()..c:upper().."]"; i = i+1
    else
      out[#out+1] = c; i = i+1
    end
  end
  return table.concat(out)
end

local function compile_rules()
  local compiled, errors = {}, {}
  for i, rule in ipairs(rules) do
    local p, dest = rule.pattern, trim(rule.folder)
    if trim(p) ~= "" or dest ~= "" then
      if trim(p) == "" or dest == "" then
        errors[#errors+1] = "Rule "..i..": both a pattern and destination are required."
      else
        local ok, pat = pcall(function()
          local s = rule.mode == "Lua pattern" and fold_pattern(p) or wildcard_to_pattern(p:lower())
          -- Lua validates some syntax lazily; actual matches are also protected.
          string.find("Validation123", s)
          return s
        end)
        if ok then
          compiled[#compiled+1] = {index=i, pattern=pat, folder=dest, wildcard=rule.mode~="Lua pattern"}
        else
          errors[#errors+1] = "Rule "..i..": invalid pattern ("..tostring(pat)..")."
        end
      end
    end
  end
  return compiled, errors
end

local function current_project()
  return reaper.EnumProjects(-1, "")
end

-- Snapshot the entire hierarchy before doing any reordering. Each node has
-- an immutable track pointer, original depth and direct parent.
local function snapshot(project)
  local roots, ordered, stack = {}, {}, {}
  for i=0,reaper.CountTracks(project)-1 do
    local t = reaper.GetTrack(project,i)
    local fd = reaper.GetMediaTrackInfo_Value(t,"I_FOLDERDEPTH")
    if fd ~= math.floor(fd) or fd > 1 then
      return nil, "Unsupported folder depth at track "..(i+1).."."
    end
    local parent = stack[#stack]
    local n = {track=t, name=get_track_name(t), original_depth=fd,
               parent=parent, children={}, index=i,
               guid=reaper.GetTrackGUID(t),
               compact=reaper.GetMediaTrackInfo_Value(t,"I_FOLDERCOMPACT"),
               mainsend=reaper.GetMediaTrackInfo_Value(t,"B_MAINSEND")}
    ordered[#ordered+1] = n
    local siblings = parent and parent.children or roots
    siblings[#siblings+1] = n
    if fd == 1 then
      stack[#stack+1] = n
    elseif fd < 0 then
      for _=1,-fd do
        if #stack == 0 then return nil,"Invalid folder closure at track "..(i+1).."." end
        stack[#stack] = nil
      end
    end
  end
  if #stack ~= 0 then
    return nil,"Project has an unclosed folder. Correct the folder hierarchy first."
  end
  return {roots=roots, ordered=ordered}
end

local function inside(node, ancestor)
  local p = node.parent
  while p do
    if p == ancestor then return true end
    p = p.parent
  end
  return false
end

local function find_index(project, track)
  for i=0,reaper.CountTracks(project)-1 do
    if reaper.GetTrack(project,i) == track then return i end
  end
end

local function has_header_content(t)
  return reaper.CountTrackMediaItems(t)>0
    or reaper.TrackFX_GetCount(t)>0 or reaper.TrackFX_GetRecCount(t)>0
    or reaper.CountTrackEnvelopes(t)>0
    or reaper.GetTrackNumSends(t,0)>0 or reaper.GetTrackNumSends(t,-1)>0
    or reaper.GetTrackNumSends(t,1)>0
end

local function fingerprint(project, tree)
  local values = {tostring(project), source_folder_name,
    tostring(keep_empty_source_folder), tostring(create_missing_folders)}
  for _, n in ipairs(tree.ordered) do
    values[#values+1] = n.guid
    values[#values+1] = n.name
    values[#values+1] = tostring(n.original_depth)
  end
  for _, rule in ipairs(rules) do
    values[#values+1] = rule.mode
    values[#values+1] = rule.pattern
    values[#values+1] = rule.folder
  end
  for i,v in ipairs(values) do values[i] = #v..":"..v end
  return table.concat(values)
end

local function analyze_project()
  local p = {project=current_project(), errors={}, groups={}, order={},
             unmatched={}, skipped={}, moves={}, new_folders={}, count=0}
  local tree, err = snapshot(p.project)
  if not tree then p.errors[1]=err; return p end
  p.tree = tree
  p.signature = fingerprint(p.project, tree)
  local target = source_folder_name:lower()
  if trim(target)=="" then p.errors[1]="Enter the exact source folder name."; return p end
  local found = {}
  for _, n in ipairs(tree.ordered) do
    if n.name:lower()==target and n.original_depth==1 then found[#found+1]=n end
  end
  if #found==0 then
    p.errors[1]="Source folder not found: "..source_folder_name..". No tracks have been moved."
    return p
  elseif #found>1 then
    p.errors[1]="Multiple folders match '"..source_folder_name.."'. Rename them uniquely. No tracks have been moved."
    return p
  end
  p.source=found[1]
  local compiled, errors=compile_rules()
  p.errors=errors
  if #errors>0 then return p end

  local by_name={}
  for _, n in ipairs(tree.ordered) do
    local k=n.name:lower()
    by_name[k]=by_name[k] or {}
    by_name[k][#by_name[k]+1]=n
  end

  -- Only direct ordinary children are candidates. Leave whole nested subtrees
  -- and their audio routing intact; no track outside the source is a candidate.
  for _, n in ipairs(p.source.children) do
    if #n.children>0 then
      p.skipped[#p.skipped+1]=n.name.." (nested folder and its children retained)"
    else
      p.count=p.count+1
      local matched
      for _, rule in ipairs(compiled) do
        local ok, a = pcall(string.find, rule.wildcard and n.name:lower() or n.name, rule.pattern)
        if not ok then
          p.errors[#p.errors+1]="Rule "..rule.index..": "..tostring(a)
          return p
        end
        if a then matched=rule; break end
      end
      if not matched then
        p.unmatched[#p.unmatched+1]=n.name
      else
        local k=matched.folder:lower()
        local g=p.groups[k]
        if not g then
          g={name=matched.folder, entries={}}
          p.groups[k]=g; p.order[#p.order+1]=g
          local candidates, ordinary_outside={},false
          for _, d in ipairs(by_name[k] or {}) do
            if d.original_depth==1 then candidates[#candidates+1]=d
            elseif d~=p.source and not inside(d,p.source) then ordinary_outside=true end
          end
          if k==target then
            g.error="Source cannot also be a destination."
          elseif #candidates>1 then
            g.error="Duplicate destination folders."
          elseif #candidates==1 then
            if inside(candidates[1],p.source) then
              g.error="Destination is inside the source folder."
            else g.node=candidates[1] end
          elseif ordinary_outside then
            g.error="A non-folder track outside the source already has this name."
          elseif not create_missing_folders then
            g.error="Destination folder not found (automatic creation disabled)."
          else
            g.node={name=g.name,children={},new=true}
            p.new_folders[#p.new_folders+1]=g.node
          end
          if g.error then p.errors[#p.errors+1]=g.name..": "..g.error end
        end
        g.entries[#g.entries+1]=n
        if not g.error then p.moves[n]=g.node end
      end
    end
  end
  p.move_count=0
  for _ in pairs(p.moves) do p.move_count=p.move_count+1 end
  p.empty_after=#p.source.children==p.move_count
  p.delete_source=p.empty_after and p.move_count>0 and not keep_empty_source_folder
  if p.delete_source and has_header_content(p.source.track) then
    p.delete_source=false
    p.keep_reason="Source header contains media, FX, automation or explicit routing; it will be retained."
  end
  return p
end

local function preview_plan(p)
  local lines={"Source folder: "..(p.source and p.source.name or source_folder_name)}
  for _, err in ipairs(p.errors) do lines[#lines+1]="ERROR: "..err end
  for _, g in ipairs(p.order) do
    local state=g.error or (g.node.new and "create at project end" or "insert at top of existing folder")
    lines[#lines+1]=g.name.." ("..#g.entries.." tracks; "..state..")"
    for _,n in ipairs(g.entries) do lines[#lines+1]="    "..n.name end
  end
  lines[#lines+1]="Unmatched tracks staying in source: "..#p.unmatched
  for _,n in ipairs(p.unmatched) do lines[#lines+1]="    "..n end
  for _,n in ipairs(p.skipped) do lines[#lines+1]="    "..n end
  if p.keep_reason then lines[#lines+1]=p.keep_reason end
  if p.empty_after then
    lines[#lines+1]=p.delete_source and "Empty source header will be deleted."
      or "Empty source header will remain as a normal track (REAPER requires a child for a folder)."
  end
  if #p.errors>0 then lines[#lines+1]="No changes permitted until errors are resolved." end
  preview_lines=lines
  status=string.format("Preview: %d eligible moves; %d unmatched; %d nested folders retained.",
    p.move_count or 0,#p.unmatched,#p.skipped)
  status_is_error=#p.errors>0
end

-- Compute expected final order/depths before touching REAPER. Original nodes
-- outside the source keep their parent and relative sibling order. New folders
-- are appended at root; moved children are inserted before existing direct
-- children, in original source order. Existing child subtrees stay together.
local function desired_tree(p)
  local function remove(node)
    local siblings=node.parent and node.parent.children or p.tree.roots
    for i,n in ipairs(siblings) do
      if n==node then table.remove(siblings,i); return end
    end
    error("Node missing from hierarchy")
  end
  for _,n in ipairs(p.new_folders) do p.tree.roots[#p.tree.roots+1]=n end
  for _,g in ipairs(p.order) do
    for i,n in ipairs(g.entries) do
      remove(n)
      n.parent=g.node
      -- Insert each moved track after the previous moved track, not after
      -- existing children. Using the source-order index avoids reversal.
      table.insert(g.node.children,i,n)
    end
  end
  if p.delete_source then remove(p.source) end
  local flat={}
  local function walk(nodes, level)
    for _,n in ipairs(nodes) do
      flat[#flat+1]={node=n, level=level}
      walk(n.children,level+1)
    end
  end
  walk(p.tree.roots,0)
  for i,e in ipairs(flat) do
    e.depth=(flat[i+1] and flat[i+1].level or 0)-e.level
  end
  return flat
end

local function set_depth(track,value)
  if reaper.GetMediaTrackInfo_Value(track,"I_FOLDERDEPTH")~=value then
    assert(reaper.SetMediaTrackInfo_Value(track,"I_FOLDERDEPTH",value),
      "Could not set folder depth.")
  end
end

-- Folder depth values are relative changes, not absolute levels.
-- A negative close marker is only legal when its folder has already opened.
-- REAPER can normalize invalid intermediate depth values; writing closing
-- values before parent headers (the v0.0.4 reverse pass) can therefore lose
-- the close markers. Reconstruct from first track to last instead.
local function describe_track(track)
  if not track then return "(project root)" end
  local ok,name=reaper.GetSetMediaTrackInfo_String(track,"P_NAME","",false)
  return ok and string.format("%q",name or "") or "(unnamed track)"
end

local function hierarchy_problem(project,flat)
  if reaper.CountTracks(project)~=#flat then
    return string.format("Track count mismatch: expected %d, observed %d.",
      #flat,reaper.CountTracks(project))
  end
  for i,e in ipairs(flat) do
    local track=reaper.GetTrack(project,i-1)
    if track~=e.node.track then
      return string.format("Track order mismatch at track %d: expected %q, observed %s.",
        i,e.node.name,describe_track(track))
    end
    local observed=reaper.GetMediaTrackInfo_Value(track,"I_FOLDERDEPTH")
    if observed~=e.depth then
      return string.format("Folder depth mismatch at track %d %q: expected %s, observed %s.",
        i,e.node.name,tostring(e.depth),tostring(observed))
    end
  end
  for i,e in ipairs(flat) do
    local expected=e.node.parent and e.node.parent.track or nil
    local observed=reaper.GetParentTrack(e.node.track)
    if observed~=expected then
      return string.format("Folder parent mismatch at track %d %q: expected %s, observed %s.",
        i,e.node.name,describe_track(expected),describe_track(observed))
    end
  end
end

local function restore_folder_depths(project,flat)
  -- Verify planned deltas before requesting any changes.
  local level=0
  for i,e in ipairs(flat) do
    assert(e.level==level and level+e.depth>=0,
      string.format("Invalid planned depth at track %d %q.",i,e.node.name))
    level=level+e.depth
  end
  assert(level==0,"Planned hierarchy does not close all folders.")

  -- Bounded retries accommodate host normalization of temporary folder
  -- closures. Never waive the final depth/parent check, and never reorder
  -- a track again here. Undo remains the fallback if the host rejects it.
  local problem
  for pass=1,3 do
    for i,e in ipairs(flat) do
      local ok,err=pcall(set_depth,e.node.track,e.depth)
      if not ok then
        error(string.format("Folder depth write failed at track %d %q: expected %s, observed %s. %s",
          i,e.node.name,tostring(e.depth),
          tostring(reaper.GetMediaTrackInfo_Value(e.node.track,"I_FOLDERDEPTH")),tostring(err)))
      end
    end
    reaper.TrackList_AdjustWindows(false)
    problem=hierarchy_problem(project,flat)
    if not problem then return end
  end
  error("Folder restoration failed after three top-down passes. "..tostring(problem))
end

local function execute_plan(p)
  local project=p.project
  if current_project()~=project then return false,"Active project changed. Preview again." end
  if reaper.GetPlayStateEx(project)~=0 then
    return false,"Stop playback or recording before organizing tracks."
  end
  if #p.errors>0 or (p.move_count or 0)==0 then
    return false,"No valid moves. No tracks were changed."
  end
  local fresh=analyze_project()
  if fresh.signature~=p.signature or #fresh.errors>0
      or fresh.delete_source~=p.delete_source then
    return false,"Project or rules changed since preview. Preview again."
  end
  p=fresh
  local selected={}
  for _,n in ipairs(p.tree.ordered) do selected[n.track]=reaper.IsTrackSelected(n.track) end
  local master=reaper.GetMasterTrack(project)
  local master_selected=reaper.IsTrackSelected(master)
  local original={}
  for _,n in ipairs(p.tree.ordered) do
    original[#original+1]={guid=n.guid,depth=n.original_depth}
  end
  local flat=desired_tree(p)
  -- Use a unique label so an older identical action cannot be undone if REAPER
  -- declines to create a new undo point after an early failure.
  local label=SCRIPT_TITLE..": organize source folder ("..
    string.format("%.6f",reaper.time_precise and reaper.time_precise() or os.clock())..")"
  reaper.Undo_BeginBlock2(project)
  reaper.PreventUIRefresh(1)
  local ok,err=xpcall(function()
    -- Temporarily neutralize depth flags so REAPER does not implicitly carry
    -- a folder's closing marker or children with a selected audio track.
    -- Playback is stopped, UI is frozen; restore the precomputed hierarchy below.
    for i=#p.tree.ordered,1,-1 do set_depth(p.tree.ordered[i].track,0) end
    for _, n in ipairs(p.tree.ordered) do
      assert(reaper.GetMediaTrackInfo_Value(n.track,"I_FOLDERDEPTH")==0,
        "Could not neutralize folder depth.")
    end
    for _,n in ipairs(p.new_folders) do
      local i=reaper.CountTracks(project)
      reaper.InsertTrackAtIndex(i,false)
      n.track=assert(reaper.GetTrack(project,i),"Could not create destination.")
      assert(reaper.GetSetMediaTrackInfo_String(n.track,"P_NAME",n.name,true),"Cannot name destination.")
      set_depth(n.track,0)
    end

    -- Move only selected source children, in reverse final order. All
    -- non-source tracks remain in their original relative order.
    -- Retain the source header until moves are complete, even if deleting.
    local anchor=nil
    for i=#flat,1,-1 do
      local n=flat[i].node
      if p.moves[n] then
        local src=assert(find_index(project,n.track),"Source child disappeared.")
        local before=anchor and assert(find_index(project,anchor),"Anchor disappeared.")
          or reaper.CountTracks(project)
        if src+1~=before then
          reaper.SetOnlyTrackSelected(n.track)
          assert(reaper.ReorderSelectedTracks(before,0),"REAPER rejected a track move.")
        end
        local actual=assert(find_index(project,n.track),"Moved track disappeared.")
        local after=anchor and assert(find_index(project,anchor),"Anchor disappeared.")
          or reaper.CountTracks(project)
        assert(actual+1==after,"REAPER placed a track at an unexpected index.")
      end
      anchor=n.track
    end
    if p.delete_source then
      assert(not has_header_content(p.source.track),"Source header is no longer empty.")
      reaper.DeleteTrack(p.source.track)
    end
    assert(reaper.CountTracks(project)==#flat,"Unexpected final track count.")
    for i,e in ipairs(flat) do
      assert(reaper.GetTrack(project,i-1)==e.node.track,"Unexpected final track order.")
    end
    -- Restore parents before their closing children; verify against the
    -- entire precomputed hierarchy, including the tracks outside the source.
    restore_folder_depths(project,flat)
    for _,e in ipairs(flat) do
      local n=e.node
      if not n.new then
        if reaper.GetMediaTrackInfo_Value(n.track,"B_MAINSEND")~=n.mainsend then
          assert(reaper.SetMediaTrackInfo_Value(n.track,"B_MAINSEND",n.mainsend),"Cannot restore main-send state.")
        end
        if #n.children>0 and reaper.GetMediaTrackInfo_Value(n.track,"I_FOLDERCOMPACT")~=n.compact then
          assert(reaper.SetMediaTrackInfo_Value(n.track,"I_FOLDERCOMPACT",n.compact),"Cannot restore folder compactness.")
        end
      end
    end
    -- Check once more after restoring original send and compactness states.
    reaper.TrackList_AdjustWindows(false)
    local problem=hierarchy_problem(project,flat)
    assert(not problem,problem)
    for _,e in ipairs(flat) do reaper.SetTrackSelected(e.node.track,selected[e.node.track] or false) end
    reaper.SetTrackSelected(master,master_selected)
  end,debug.traceback)

  reaper.PreventUIRefresh(-1)
  reaper.Undo_EndBlock2(project,label,-1)
  if not ok then
    local restored=false
    if reaper.Undo_CanUndo2(project)==label then
      reaper.Undo_DoUndo2(project)
      restored=reaper.CountTracks(project)==#original
      if restored then
        for i,n in ipairs(original) do
          local t=reaper.GetTrack(project,i-1)
          if reaper.GetTrackGUID(t)~=n.guid or reaper.GetMediaTrackInfo_Value(t,"I_FOLDERDEPTH")~=n.depth then
            restored=false; break
          end
        end
      end
    end
    reaper.TrackList_AdjustWindows(false); reaper.UpdateArrange()
    return false,"Organization stopped: "..tostring(err)..(restored
      and "\nOriginal track order and folder depths restored by Undo."
      or "\nAutomatic rollback could not be verified. Check the project and Undo history.")
  end
  reaper.TrackList_AdjustWindows(false); reaper.UpdateArrange()
  local report={"TRACK TO FOLDERS (eowLabs) - RESULTS","Source folder: "..p.source.name,
    "Track placement: immediately below destination folder headers.",
    "Tracks moved: "..p.move_count,"Destination folders created: "..#p.new_folders,
    "Unmatched tracks left in source: "..#p.unmatched,
    "Nested source folders retained: "..#p.skipped}
  if p.empty_after then
    report[#report+1]=p.delete_source and "Empty source header deleted."
      or "Empty source header retained as an ordinary track."
  end
  if p.keep_reason then report[#report+1]=p.keep_reason end
  for _,g in ipairs(p.order) do
    report[#report+1]=g.name..":"
    for _,n in ipairs(g.entries) do report[#report+1]="  "..n.name end
  end
  for _,n in ipairs(p.unmatched) do report[#report+1]="Unmatched: "..n end
  for _,n in ipairs(p.skipped) do report[#report+1]="Retained: "..n end
  report[#report+1]="Complete. Undo: one grouped Track Organizer action."
  preview_lines=report
  console(table.concat(report,"\n"))
  return true,string.format("Finished: %d moved; %d folders created.",p.move_count,#p.new_folders)
end

local function draw_assignment_rules()
  if not section_open("rules","Assignment Rules") then return end
  note("Rules run top to bottom. The first matching rule wins.")
  reaper.ImGui_Separator(ctx)

  if reaper.ImGui_BeginChild(ctx, "rule_list", 0, math.floor(155*frame_font_size/14), reaper.ImGui_ChildFlags_Borders(),
      reaper.ImGui_WindowFlags_HorizontalScrollbar()) then
    if #rules == 0 then note("No rules. Select Add Rule to begin.") end
    for i, rule in ipairs(rules) do
      reaper.ImGui_PushID(ctx, i)
      local label = string.format("%02d  %s  ->  %s", i,
        rule.pattern ~= "" and rule.pattern or "(empty pattern)",
        rule.folder ~= "" and rule.folder or "(no folder)")
      if reaper.ImGui_Selectable(ctx, label, selected_rule == i) then selected_rule = i end
      reaper.ImGui_PopID(ctx)
    end
    reaper.ImGui_EndChild(ctx)
  end

  if reaper.ImGui_Button(ctx, "Add Rule") then add_rule() end
  same_line_if_wide()
  if reaper.ImGui_Button(ctx, "Remove Selected") and selected_rule >= 1 and selected_rule <= #rules then
    remove_rule(selected_rule)
  end
  same_line_if_wide()
  if reaper.ImGui_Button(ctx, "Move Up") and selected_rule >= 1 then move_rule_up(selected_rule) end
  same_line_if_wide()
  if reaper.ImGui_Button(ctx, "Move Down") and selected_rule >= 1 then move_rule_down(selected_rule) end

end

local function draw_selected_rule_editor()
  if not section_open("edit_rule","Edit Selected Rule") then return end
  if selected_rule >= 1 and selected_rule <= #rules then
    local rule = rules[selected_rule]
    wide_field("Matching mode")
    local changed, new_mode = reaper.ImGui_Combo(ctx, "##matching_mode",
      rule.mode == "Lua pattern" and 1 or 0, "Wildcard\0Lua pattern\0")
    if changed then rule.mode = (new_mode == 1) and "Lua pattern" or "Wildcard" end
    wide_field("Track name pattern")
    local changed_pattern, new_pattern = reaper.ImGui_InputText(ctx, "##track_name_pattern", rule.pattern)
    if changed_pattern then rule.pattern = new_pattern end
    wide_field("Destination folder name")
    local changed_folder, new_folder = reaper.ImGui_InputText(ctx, "##destination_folder_name", rule.folder)
    if changed_folder then rule.folder = new_folder end
    if rule.mode == "Wildcard" then
      note("Wildcard: * = any characters; ? = one character. Matching is case-insensitive.")
    else
      note("Lua pattern literals ignore case. Examples: ^Gtr, Snare.*Top$, ^Vox[%s%d]")
    end
  else
    note("Select a rule to edit its fields.")
  end
end

local function draw_preset_panel()
  if not section_open("presets","Global Presets") then return end
  note("Presets are stored in REAPER's resource folder and shared by all projects.")
  local label = selected_preset ~= "" and selected_preset or "Select a preset..."
  wide_field("Available presets")
  if reaper.ImGui_BeginCombo(ctx, "##available_presets", label) then
    for _, name in ipairs(preset_names) do
      local selected = name == selected_preset
      if reaper.ImGui_Selectable(ctx, name, selected) then selected_preset = name end
      if selected then reaper.ImGui_SetItemDefaultFocus(ctx) end
    end
    reaper.ImGui_EndCombo(ctx)
  end
  if reaper.ImGui_Button(ctx, "Load Selected") then load_preset(selected_preset) end
  same_line_if_wide()
  if reaper.ImGui_Button(ctx, "Refresh List") then refresh_presets() end
  same_line_if_wide()
  if reaper.ImGui_Button(ctx, "Delete Selected") then delete_preset(selected_preset) end
  wide_field("Preset name")
  local changed, new_name = reaper.ImGui_InputText(ctx, "##preset_name", preset_name_input)
  if changed then preset_name_input = new_name end
  if reaper.ImGui_Button(ctx, "Save Preset") then save_preset(preset_name_input) end
end

local function draw_preview()
  reaper.ImGui_Separator(ctx)
  if not section_open("preview","Assignment Preview / Results") then return end
  if reaper.ImGui_BeginChild(ctx, "preview_output", 0, math.floor(190*frame_font_size/14), reaper.ImGui_ChildFlags_Borders()) then
    for _, line in ipairs(preview_lines) do reaper.ImGui_TextWrapped(ctx, line) end
    reaper.ImGui_EndChild(ctx)
  end
end

local function show_error(msg)
  status, status_is_error = msg, true
  console(SCRIPT_TITLE..": "..msg)
  reaper.ShowMessageBox(msg, SCRIPT_TITLE, 0)
end

local function handle_action(action)
  if action == "preview" or action == "organize" then
    pending_plan = nil
    -- Prompt every time Organize is requested; Preview prompts if not yet named.
    if action == "organize" or trim(source_folder_name)=="" then
      local ok, value = reaper.GetUserInputs(SCRIPT_TITLE.." - Source Folder",1,
        "Exact source folder name:",source_folder_name)
      if not ok then status, status_is_error="Cancelled. No tracks moved.",false; return end
      source_folder_name=value
    end
    local plan=analyze_project()
    preview_plan(plan)
    set_section_expanded("preview",true)
    if #plan.errors>0 then
      show_error(table.concat(plan.errors,"\n").."\nNo tracks were moved.")
    elseif (plan.move_count or 0)==0 then
      status,status_is_error="No matching tracks in the source folder. No changes made.",false
    elseif action=="organize" then
      pending_plan=plan
      status,status_is_error="Review the preview, then click Apply Moves to confirm.",false
    end
  elseif action=="apply" and pending_plan then
    local plan=pending_plan
    pending_plan=nil
    local ok,message=execute_plan(plan)
    set_section_expanded("preview",true)
    status,status_is_error=message,not ok
    if not ok then show_error(message) end
  end
end

local function draw_source_folder()
  if not section_open("source","Source Folder") then return end
  wide_field("Exact source folder name")
  local changed, value=reaper.ImGui_InputText(ctx,"##source_folder_name",source_folder_name)
  if changed then source_folder_name=value; pending_plan=nil end
  changed,value=reaper.ImGui_Checkbox(ctx,"Keep empty source",keep_empty_source_folder)
  if changed then keep_empty_source_folder=value; pending_plan=nil end
  changed,value=reaper.ImGui_Checkbox(ctx,"Create missing folders",create_missing_folders)
  if changed then create_missing_folders=value; pending_plan=nil end
  note("Only direct non-folder tracks within the named source are moved.")
  note("A retained empty folder becomes an ordinary track.")
end

local function loop()
  if not window_open then return end
  -- Inspect/restore native tabs before starting this frame, not during ImGui drawing.
  local flags=startup_window_flags()
  -- Font selection takes effect at the start of the next frame. On 0.9,
  -- attach a new size before beginning the ImGui frame.
  frame_font_size=font_size
  frame_fonts=prepare_fonts(frame_font_size)
  if show_header then prepare_header_resources() end
  push_font(frame_fonts.regular)
  local color_count=push_ui_style()
  reaper.ImGui_SetNextWindowSize(ctx,820,900,reaper.ImGui_Cond_FirstUseEver())
  apply_dock_request()
  local visible,open=reaper.ImGui_Begin(ctx,SCRIPT_TITLE.." v"..SCRIPT_VERSION.."###TrackToFolders",true,flags)
  window_open=open
  if visible then
    draw_title_header()
    draw_dock_controls()
    draw_startup_controls()
    draw_readability_controls()
    draw_source_folder()
    draw_assignment_rules()
    draw_selected_rule_editor()
    draw_preset_panel()
    reaper.ImGui_Separator(ctx)
    if reaper.ImGui_Button(ctx,"Preview Assignments") then requested_action="preview" end
    same_line_if_wide()
    if reaper.ImGui_Button(ctx,"Organize Tracks...") then requested_action="organize" end
    if pending_plan then
      reaper.ImGui_TextWrapped(ctx,"Confirm the displayed preview before applying:")
      if reaper.ImGui_Button(ctx,"Apply Moves") then requested_action="apply" end
      same_line_if_wide()
      if reaper.ImGui_Button(ctx,"Cancel Moves") then
        pending_plan=nil
        status,status_is_error="Cancelled. No tracks moved.",false
      end
    end
    draw_preview()
    reaper.ImGui_Separator(ctx)
    if status_is_error then
      local error_rgb=luminance(frame_palette.WindowBg)<0.35 and 0xFFB09B or 0x8A2517
      local count=push_color("Text",readable_text(error_rgb,frame_palette.WindowBg))
      reaper.ImGui_TextWrapped(ctx,status)
      pop_colors(count)
    else
      reaper.ImGui_TextWrapped(ctx,status)
    end
    reaper.ImGui_End(ctx)
  end
  reaper.ImGui_PopStyleVar(ctx,3)
  reaper.ImGui_PopStyleColor(ctx,color_count)
  reaper.ImGui_PopFont(ctx)
  -- File writes and native modal prompts take place outside the ImGui frame.
  if requested_startup~=nil then
    local enable=requested_startup
    requested_startup=nil
    local call_ok,ok,message=xpcall(function() return configure_startup(enable) end,debug.traceback)
    if not call_ok then
      show_error("Startup preference could not be changed: "..tostring(ok))
    elseif not ok then
      show_error(message)
    else
      status,status_is_error=message,false
      console(SCRIPT_TITLE..": "..message)
    end
  end
  -- Run native modal prompts after closing the ImGui frame.
  if window_open then
    local action=requested_action
    requested_action=nil
    if action then
      local ok,err=xpcall(function() handle_action(action) end,debug.traceback)
      if not ok then pending_plan=nil; show_error("Operation stopped: "..tostring(err)) end
    end
    reaper.defer(loop)
  end
  -- ReaImGui automatically releases an unused context. No DestroyContext call.
end

-- Optional test seam, never activated during normal REAPER use.
if rawget(_G,"TRACK_ORGANIZER_TEST") then
  return {
    set=function(name,keep,create,new_rules)
      source_folder_name=name
      keep_empty_source_folder=keep
      create_missing_folders=create
      rules=new_rules
    end,
    analyze=analyze_project, execute=execute_plan, preview=preview_plan,
    snapshot=snapshot,
    configure_startup=configure_startup, startup_enabled=startup_enabled,
    startup_entry=STARTUP_BLOCK, legacy_startup_entry=LEGACY_STARTUP_BLOCK,
    get_display=function()
      local result={font_size=font_size,expanded=display_expanded,show_header=show_header,colors={}}
      for key,value in pairs(display_colors) do result.colors[key]=value end
      return result
    end,
    set_display_color=set_display_color, set_display_expanded=set_display_expanded,
    set_show_header=set_show_header,
    set_font_size=set_font_size, reset_display=reset_display, build_palette=build_palette,
  }
end

-- The license prompt has its own window identity; it must never inherit or
-- alter the saved Docker position of the organizer. Persist only acceptance
-- of the exact license text (not the release version or a user's identity).
do
  local LICENSE_KEY = "license_accepted"
  -- A content fingerprint plus independent license revision invalidates
  -- earlier acceptances when the agreement is revised. Not a security hash.
  local hash = 2166136261
  for i=1,#LICENSE_TEXT do
    hash = ((hash ~ LICENSE_TEXT:byte(i)) * 16777619) & 0xffffffff
  end
  local token = LICENSE_REVISION..":"..string.format("%08x",hash)
  local function accepted()
    if not reaper.GetExtState then return false end
    local ok,value=pcall(reaper.GetExtState,DOCK_EXTSECTION,LICENSE_KEY)
    return ok and value==token
  end
  local function start_organizer()
    refresh_presets()
    -- Give REAPER a scheduler cycle before the first organizer frame.
    reaper.defer(loop)
  end

  if accepted() then
    start_organizer()
  else
    local error_message
    local function license_loop()
      local r=reaper
      local chosen
      -- Fixed, readable license appearance. Do not change saved preferences.
      local f=prepare_fonts(16)
      push_font(f.regular,16)
      local colors=push_colors({
        {"Text",0xF6F7F9},{"WindowBg",0x20242A},{"ChildBg",0x181C21},
        {"Button",0x384A5F},{"ButtonHovered",0x49637E},{"ButtonActive",0x355E87},
        {"TitleBg",0x20242A},{"TitleBgActive",0x384A5F}
      })
      r.ImGui_SetNextWindowSize(ctx,700,600,r.ImGui_Cond_FirstUseEver())
      local flags=0
      if r.ImGui_WindowFlags_NoDocking then flags=flags | r.ImGui_WindowFlags_NoDocking() end
      if r.ImGui_WindowFlags_NoCollapse then flags=flags | r.ImGui_WindowFlags_NoCollapse() end
      -- No saved Docker request is consumed until the main window opens.
      local visible,open=r.ImGui_Begin(ctx,SCRIPT_TITLE.." - Software License###TrackToFoldersLicense",true,flags)
      if visible then
        push_font(f.bold,16)
        r.ImGui_TextWrapped(ctx,"eowLABS | Software License, Terms of Use and Disclaimer")
        r.ImGui_PopFont(ctx)
        r.ImGui_TextWrapped(ctx,"Review the complete agreement below before continuing.")
        local child_height=-86
        if error_message then child_height=-130 end
        if r.ImGui_BeginChild(ctx,"license_terms",0,child_height,r.ImGui_ChildFlags_Borders()) then
          -- Render every paragraph; the child window scrolls independently.
          for paragraph in (LICENSE_TEXT.."\n"):gmatch("(.-)\n") do
            if paragraph=="" then
              r.ImGui_TextWrapped(ctx," ")
            else
              r.ImGui_TextWrapped(ctx,paragraph)
            end
          end
          r.ImGui_EndChild(ctx)
        end
        if error_message then r.ImGui_TextWrapped(ctx,error_message) end
        r.ImGui_TextWrapped(ctx,"Accept & Continue confirms that you agree to these terms.")
        if r.ImGui_Button(ctx,"Decline") then chosen="decline" end
        r.ImGui_SameLine(ctx)
        if r.ImGui_Button(ctx,"Accept & Continue") then chosen="accept" end
        r.ImGui_End(ctx)
      end
      pop_colors(colors)
      r.ImGui_PopFont(ctx)
      -- A closed window or explicit decline ends the action, releasing the
      -- existing session guard via atexit. No project edits or preset writes.
      if not open or chosen=="decline" then return end
      if chosen=="accept" then
        local ok=r.SetExtState and pcall(r.SetExtState,DOCK_EXTSECTION,LICENSE_KEY,token,true)
        if ok and accepted() then
          start_organizer()
          return
        end
        error_message="Acceptance could not be saved. Please check REAPER's preferences and try again."
      end
      r.defer(license_loop)
    end
    reaper.defer(license_loop)
  end
end

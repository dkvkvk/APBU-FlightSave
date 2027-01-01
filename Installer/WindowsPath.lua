    -- In UE4SS 4.0 the Lua file name is UTF-8 but Windows may open native
    -- modules using the local ANSI code page. Keep non-ASCII bytes out of
    -- the load path by using the game's Win64 working directory.
    local fn,why
    local localDir=dir:gsub("\\","/"):lower()
    if dir:find("[\128-\255]") and localDir:match("/trashjet/binaries/win64/ue4ss/mods/tjmultiplayersave/scripts/$") then
        local exe=io.open("TrashJet-Win64-Shipping.exe","rb")
        if exe then
            local gameSize=exe:seek("end")
            exe:close()
            if gameSize==170912768 then
                fn,why=package.loadlib(".\\ue4ss\\Mods\\TJMultiplayerSave\\Scripts\\FlightMenu.dll","ReadFlightMenu")
            end
        end
    end
    if not fn then fn,why=package.loadlib(dir.."FlightMenu.dll","ReadFlightMenu") end

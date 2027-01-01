-- Minimal, clean, UTF-8 safe pure-Lua JSON encoder/decoder for TJMultiplayerSave

local json = {}
-- Keep [] distinct from {} and allow callers to mark newly created empty lists.
local arrays = setmetatable({}, { __mode = "k" })
function json.array(t)
    t = t or {}
    arrays[t] = true
    return t
end

local escape_char_map = {
    ["\\"] = "\\\\",
    ["\""] = "\\\"",
    ["\b"] = "\\b",
    ["\f"] = "\\f",
    ["\n"] = "\\n",
    ["\r"] = "\\r",
    ["\t"] = "\\t",
}

local function escape_char(c)
    return escape_char_map[c] or string.format("\\u%04x", c:byte())
end

local function encode_string(val)
    return '"' .. val:gsub('[%z\1-\31\\"]', escape_char) .. '"'
end

local function is_array(t)
    local count = 0
    local max_i = 0
    for k, _ in pairs(t) do
        if type(k) ~= "number" or k < 1 or math.floor(k) ~= k then
            return false, 0
        end
        if k > max_i then max_i = k end
        count = count + 1
    end
    if count == 0 then return arrays[t] == true, 0 end
    if max_i ~= count then return false, 0 end
    return true, count
end

local encode_val

local function encode_table(t, indent, level)
    local arr, n = is_array(t)
    local next_level = level + 1
    local pad = indent and ("\n" .. string.rep(indent, next_level)) or ""
    local pad_close = indent and ("\n" .. string.rep(indent, level)) or ""
    local sep = indent and ", " or ","

    if arr then
        local parts = {}
        for i = 1, n do
            parts[i] = encode_val(t[i], indent, next_level)
        end
        if indent and n > 0 and type(t[1]) == "table" then
            return "[" .. pad .. table.concat(parts, "," .. pad) .. pad_close .. "]"
        end
        return "[" .. table.concat(parts, sep) .. "]"
    else
        local keys = {}
        for k, _ in pairs(t) do
            if type(k) == "string" then
                table.insert(keys, k)
            else
                error("save contains a sparse or mixed-key array")
            end
        end
        table.sort(keys)
        if #keys == 0 then return "{}" end
        local parts = {}
        local colon = indent and ": " or ":"
        for _, k in ipairs(keys) do
            local v = t[k]
            if v ~= nil then
                table.insert(parts, encode_string(k) .. colon .. encode_val(v, indent, next_level))
            end
        end
        if #parts == 0 then return "{}" end
        if indent then
            return "{" .. pad .. table.concat(parts, "," .. pad) .. pad_close .. "}"
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
end

encode_val = function(val, indent, level)
    local t = type(val)
    if val == nil then
        return "null"
    elseif t == "boolean" then
        return val and "true" or "false"
    elseif t == "number" then
        if val ~= val or val == math.huge or val == -math.huge then
            error("save contains a non-finite number")
        end
        if math.floor(val) == val and math.abs(val) < 9007199254740992 then
            return string.format("%.0f", val)
        end
        return string.format("%.17g", val)
    elseif t == "string" then
        return encode_string(val)
    elseif t == "table" then
        return encode_table(val, indent, level)
    else
        return "null"
    end
end

function json.encode(val, pretty)
    return encode_val(val, pretty and "  " or nil, 0)
end

-- Decoder
local function utf8_from_codepoint(cp)
    if cp <= 0x7F then
        return string.char(cp)
    elseif cp <= 0x7FF then
        return string.char(
            0xC0 + math.floor(cp / 0x40),
            0x80 + (cp % 0x40)
        )
    elseif cp <= 0xFFFF then
        return string.char(
            0xE0 + math.floor(cp / 0x1000),
            0x80 + (math.floor(cp / 0x40) % 0x40),
            0x80 + (cp % 0x40)
        )
    else
        return string.char(
            0xF0 + math.floor(cp / 0x40000),
            0x80 + (math.floor(cp / 0x1000) % 0x40),
            0x80 + (math.floor(cp / 0x40) % 0x40),
            0x80 + (cp % 0x40)
        )
    end
end

function json.decode(str)
    if type(str) ~= "string" then return nil, "not a string" end
    -- Strip optional UTF-8 BOM
    if str:sub(1, 3) == "\239\187\191" then
        str = str:sub(4)
    end
    local pos = 1
    local len = #str

    local function skip_ws()
        local _, e = str:find("^[ \t\r\n]*", pos)
        if e then pos = e + 1 end
    end

    local parse_val

    local function parse_string()
        pos = pos + 1 -- skip opening "
        local out = {}
        while pos <= len do
            local c = str:sub(pos, pos)
            if c == '"' then
                pos = pos + 1
                local value = table.concat(out)
                if not utf8.len(value) then return nil, "invalid UTF-8 string" end
                return value
            elseif c == "\\" then
                pos = pos + 1
                local esc = str:sub(pos, pos)
                pos = pos + 1
                if esc == '"' then table.insert(out, '"')
                elseif esc == "\\" then table.insert(out, "\\")
                elseif esc == "/" then table.insert(out, "/")
                elseif esc == "b" then table.insert(out, "\b")
                elseif esc == "f" then table.insert(out, "\f")
                elseif esc == "n" then table.insert(out, "\n")
                elseif esc == "r" then table.insert(out, "\r")
                elseif esc == "t" then table.insert(out, "\t")
                elseif esc == "u" then
                    local hex = str:sub(pos, pos + 3)
                    pos = pos + 4
                    if not hex:match("^%x%x%x%x$") then return nil, "invalid unicode escape" end
                    local cp = tonumber(hex, 16)
                    -- Handle UTF-16 surrogate pairs
                    if cp >= 0xD800 and cp <= 0xDBFF and str:sub(pos, pos + 1) == "\\u" then
                        local hex2 = str:sub(pos + 2, pos + 5)
                        local cp2 = hex2:match("^%x%x%x%x$") and tonumber(hex2, 16)
                        if cp2 and cp2 >= 0xDC00 and cp2 <= 0xDFFF then
                            pos = pos + 6
                            cp = 0x10000 + (cp - 0xD800) * 0x400 + (cp2 - 0xDC00)
                        end
                    end
                    if cp >= 0xD800 and cp <= 0xDFFF then return nil, "unpaired surrogate" end
                    table.insert(out, utf8_from_codepoint(cp))
                else
                    return nil, "invalid escape"
                end
            else
                local s, e = str:find('[^"\\]+', pos)
                if not s then break end
                local chunk = str:sub(s, e)
                if chunk:find("[%z\1-\31]") then return nil, "unescaped control character" end
                table.insert(out, chunk)
                pos = e + 1
            end
        end
        return nil, "unterminated string"
    end

    local function parse_number()
        local start = pos
        if str:sub(pos,pos) == "-" then pos = pos + 1 end
        local function digits()
            local _, last = str:find("^%d+",pos)
            if not last then return false end
            pos = last+1
            return true
        end
        if str:sub(pos,pos) == "0" then
            pos = pos + 1
        elseif not digits() then
            return nil, "invalid number at " .. start
        end
        if str:sub(pos,pos) == "." then
            pos = pos + 1
            if not digits() then return nil, "invalid decimal at " .. start end
        end
        if str:find("^[eE]",pos) then
            pos = pos + 1
            if str:find("^[+-]",pos) then pos = pos + 1 end
            if not digits() then return nil, "invalid exponent at " .. start end
        end
        local n = tonumber(str:sub(start,pos-1))
        if not n or n ~= n or math.abs(n) == math.huge then return nil, "number out of range" end
        return n
    end

    local function parse_array()
        pos = pos + 1 -- skip [
        local arr = json.array()
        skip_ws()
        if str:sub(pos, pos) == "]" then
            pos = pos + 1
            return arr
        end
        while pos <= len do
            local v, err = parse_val()
            if err then return nil, err end
            table.insert(arr, v)
            skip_ws()
            local c = str:sub(pos, pos)
            if c == "]" then
                pos = pos + 1
                return arr
            elseif c == "," then
                pos = pos + 1
                skip_ws()
            else
                return nil, "expected ',' or ']' at " .. pos
            end
        end
        return nil, "unterminated array"
    end

    local function parse_object()
        pos = pos + 1 -- skip {
        local obj = {}
        skip_ws()
        if str:sub(pos, pos) == "}" then
            pos = pos + 1
            return obj
        end
        while pos <= len do
            skip_ws()
            if str:sub(pos, pos) ~= '"' then
                return nil, "expected string key at " .. pos
            end
            local k, err = parse_string()
            if err then return nil, err end
            if obj[k] ~= nil then return nil, "duplicate field: " .. k end
            skip_ws()
            if str:sub(pos, pos) ~= ":" then
                return nil, "expected ':' at " .. pos
            end
            pos = pos + 1
            skip_ws()
            local v, verr = parse_val()
            if verr then return nil, verr end
            obj[k] = v
            skip_ws()
            local c = str:sub(pos, pos)
            if c == "}" then
                pos = pos + 1
                return obj
            elseif c == "," then
                pos = pos + 1
                skip_ws()
            else
                return nil, "expected ',' or '}' at " .. pos
            end
        end
        return nil, "unterminated object"
    end

    parse_val = function()
        skip_ws()
        if pos > len then return nil, "unexpected end of input" end
        local c = str:sub(pos, pos)
        if c == '"' then return parse_string()
        elseif c == "{" then return parse_object()
        elseif c == "[" then return parse_array()
        elseif c == "t" and str:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
        elseif c == "f" and str:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
        elseif c == "n" and str:sub(pos, pos + 3) == "null" then return nil, "null is not valid in a checkpoint"
        else return parse_number()
        end
    end

    local ok, res, err = pcall(parse_val)
    if not ok then return nil, tostring(res) end
    if err then return nil, err end
    skip_ws()
    if pos <= len then return nil, "unexpected trailing data at " .. pos end
    return res, err
end

return json

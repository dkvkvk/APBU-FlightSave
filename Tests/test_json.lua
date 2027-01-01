local j=newGame().json
local function decode(s)
    local data,err=j.decode(s)
    assert(not err,tostring(err))
    return data
end
check("Chinese text, escaped quotes, emoji and negatives",function()
    local t={name='测试"机长" ✈️😀\n',money=-125,selected=-1,level={false,true,0.42}}
    local r=decode(j.encode(t,true))
    eq(r.name,t.name) eq(r.money,-125) eq(r.selected,-1) eq(r.level[1],false) eq(r.level[3],.42)
end)
check("Windows UTF-8 BOM and CRLF",function()
    eq(decode('\239\187\191{\r\n  "Day": 7\r\n} \r\n').Day,7)
end)
check("valid Unicode escape pair",function() eq(decode([["\uD83D\uDE00"]]),"😀") end)
check("empty weather list remains an array",function()
    eq(j.encode(decode('{"Cells":[]}')),'{"Cells":[]}')
end)
check("items never silently lost when Lua slot 2 is empty",function()
    local ok,s=pcall(j.encode,{[1]={id=1},[3]={id=3}})
    assert(not ok or s==nil or (s:find('"id":1') and s:find('"id":3')),"encoded "..tostring(s))
end)
check("no index shift on null or reject it",function()
    local row,err=j.decode('[1,null,3]')
    assert(err or row[3]==3,"third item moved to position 2")
end)
check("route coordinate stays within 0.01",function()
    local v=55787.234375
    local r=decode(j.encode({X=v})).X
    assert(math.abs(v-r)<=0.01,"coordinate "..v.." -> "..r)
end)
local samples={
    {"cut at midpoint",'{"Day":7,"Money":'},
    {"truncated object",'{"Day":7'},
    {"trailing text",'{"Day":7}junk'},
    {"second JSON document",'{"Day":7}{"Day":1}'},
    {"incomplete exponent",'{"Money":1e}'},
    {"leading zero",'{"Day":07}'},
    {"invalid escape",'{"name":"\\q"}'},
    {"invalid Unicode escape",'{"name":"\\uZZZZ"}'},
    {"unpaired surrogate",'{"name":"\\uD800"}'},
    {"raw control character",'{"name":"a\nb"}'},
    {"duplicate key",'{"Day":7,"Day":1}'},
    {"nonfinite number",'{"Money":1e999}'}
}
for _,sample in ipairs(samples) do
    check("reject "..sample[1], function()
        local r,err=j.decode(sample[2])
        assert(err and r==nil,"input accepted")
    end)
end
return finish()

-- Compact, data-only SavedVariables format. The dictionary is part of
-- format 1: never reorder or reuse a code. Unknown strings are literal.
local _, addon = ...
local Codec = {}
local CHUNK_BYTES = 65536
local MAX_DEPTH = 64
local dictionary = {
    "schemaVersion", "markets", "items", "itemKeys", "referenceBlocks",
    "referenceBlockDay", "itemID", "name", "link", "icon", "quality",
    "latest", "quantity", "seenAt", "source", "days", "low", "high",
    "reference", "referenceAt", "referenceCoverage", "referenceBlockCount",
    "importedReference", "itemKey", "itemLevel", "itemSuffix",
    "battlePetSpeciesID", "isCommodity", "inferred", "bagSlots",
    "requiredLevel", "browse", "full", "partial", "detail", "aux",
    "searchHistory", "position", "lastFullRequest", "order", "expression",
    "bookmarked", "categoryPath", "options", "searchSerial",
    "searchOrderVersion",
}
local codes, strings = {}, {}
for i, word in ipairs(dictionary) do
    local code = string.char(i <= 26 and 64 + i or 70 + i)
    codes[word], strings[code] = code, word
end

local function Finite(n)
    return n == n and n > -math.huge and n < math.huge
end

local function KeyType(key)
    local kind = type(key)
    return kind == "string" or kind == "number" or kind == "boolean"
end

function Codec.Encode(db, checkpoint)
    assert(type(db) == "table", "Expected an auction database")
    local chunks, buffer, bytes, total = {}, {}, 0, 0
    local active, numbers = {}, {}
    local tokens = 0
    local function Flush()
        if bytes == 0 then return end
        chunks[#chunks + 1] = table.concat(buffer)
        total = total + bytes
        buffer, bytes = {}, 0
    end
    local function Write(token)
        -- Never split a token; unusually long literal strings are allowed
        -- to occupy their own chunk. Normal chunks stay below 64 KiB.
        if bytes + #token > CHUNK_BYTES then Flush() end
        buffer[#buffer + 1] = token
        bytes = bytes + #token
        if checkpoint then
            tokens = tokens + 1
            if tokens >= 32 then
                tokens = 0
                checkpoint()
            end
        end
    end
    local function Encode(value, depth)
        local kind = type(value)
        if kind == "table" then
            assert(depth <= MAX_DEPTH and not active[value],
                "Unsupported cyclic or deeply nested auction data")
            active[value] = true
            Write("{")
            for key, entry in pairs(value) do
                assert(KeyType(key), "Unsupported auction key type")
                Encode(key, depth + 1)
                Encode(entry, depth + 1)
            end
            Write("}")
            active[value] = nil
        elseif kind == "string" then
            Write(codes[value] or ("$" .. #value .. ":" .. value))
        elseif kind == "number" then
            assert(Finite(value), "Non-finite auction number")
            local token = numbers[value]
            if not token then
                -- 17 significant digits round-trip a Lua double.
                token = "#" .. string.format("%.17g", value) .. ";"
                numbers[value] = token
            end
            Write(token)
        elseif kind == "boolean" then
            Write(value and "+" or "-")
        else
            error("Unsupported auction value type: " .. kind)
        end
    end
    Encode(db, 0)
    Flush()
    return { formatVersion = 1, bytes = total, chunks = chunks }
end

function Codec.Decode(packed)
    assert(type(packed) == "table" and packed.formatVersion == 1,
        "Unknown auction storage format")
    local chunks = packed.chunks
    assert(type(chunks) == "table" and #chunks > 0,
        "Missing auction storage chunks")
    local bytes, count = 0, 0
    for i, chunk in pairs(chunks) do
        assert(type(i) == "number" and i % 1 == 0
            and i >= 1 and i <= #chunks and type(chunk) == "string"
            and #chunk > 0, "Invalid auction storage chunk")
        bytes, count = bytes + #chunk, count + 1
    end
    assert(count == #chunks and bytes == packed.bytes,
        "Incomplete auction storage")
    local index, position, chunk = 1, 1, chunks[1]
    local numbers = {}
    local function Next()
        if position > #chunk then
            index = index + 1
            chunk, position = chunks[index] or "", 1
        end
        local token = chunk:sub(position, position)
        assert(token ~= "", "Unexpected end of auction storage")
        position = position + 1
        return token
    end
    local function Decode(token, depth)
        local word = strings[token]
        if word then return word end
        if token == "{" then
            assert(depth <= MAX_DEPTH, "Auction storage is too deeply nested")
            local result = {}
            local keyToken = Next()
            while keyToken ~= "}" do
                local key = Decode(keyToken, depth + 1)
                assert(KeyType(key) and result[key] == nil,
                    "Invalid or duplicate auction storage key")
                result[key] = Decode(Next(), depth + 1)
                keyToken = Next()
            end
            return result
        elseif token == "$" then
            local finish = chunk:find(":", position, true)
            assert(finish, "Invalid auction string length")
            local length = tonumber(chunk:sub(position, finish - 1))
            assert(length and length >= 0 and length % 1 == 0
                and length <= #chunk - finish, "Truncated auction string")
            position = finish + 1 + length
            return chunk:sub(finish + 1, position - 1)
        elseif token == "#" then
            local finish = chunk:find(";", position, true)
            assert(finish, "Invalid auction number")
            local literal = chunk:sub(position, finish - 1)
            position = finish + 1
            local number = numbers[literal]
            if number == nil then
                number = tonumber(literal)
                assert(number and Finite(number), "Invalid auction number")
                numbers[literal] = number
            end
            return number
        elseif token == "+" then
            return true
        elseif token == "-" then
            return false
        end
        error("Unknown auction storage token")
    end
    local result = Decode(Next(), 0)
    assert(type(result) == "table" and index == #chunks
        and position == #chunk + 1, "Trailing or invalid auction storage")
    return result
end

if type(addon) == "table" then addon.StorageCodec = Codec end
return Codec

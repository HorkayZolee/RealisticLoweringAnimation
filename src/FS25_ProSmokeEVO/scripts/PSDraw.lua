-- ProSmoke EVO: drawing kit of the menu. Everything is given in pixels of a 1080 lines high screen, measured from the
-- top left corner of the panel (PSDraw.setOrigin), so the menu looks the same at every resolution and aspect ratio.
PSDraw = {}
local D = PSDraw

D.FILES = {
    pixel = "hud/psPixel.dds", disc = "hud/psDisc.dds", shadow = "hud/psShadow.dds", header = "hud/psHeader.dds", sky = "hud/psSky.dds",
    smoke = "hud/psIconSmoke.dds", air = "hud/psIconAir.dds", engine = "hud/psIconEngine.dds", vehicle = "hud/psIconVehicle.dds",
    video = "hud/psIconVideo.dds", close = "hud/psIconClose.dds", reset = "hud/psIconReset.dds", play = "hud/psIconPlay.dds"
}
D.overlays = {}
D.ox, D.oy = 0, 0
D.alpha = 1

function D.load()
    for name, file in pairs(D.FILES) do
        if D.overlays[name] == nil then
            local id = createImageOverlay(Utils.getFilename(file, PSUtil.MOD_DIR))
            if id ~= nil and id ~= 0 then
                D.overlays[name] = id
            else
                PSUtil.warning("'%s' could not be loaded", file)
            end
        end
    end
    return D.overlays.pixel ~= nil and D.overlays.disc ~= nil
end

function D.unload()
    for name, id in pairs(D.overlays) do
        delete(id)
        D.overlays[name] = nil
    end
end

-- sRGB 0..255 to the linear colours of the renderer
function D.rgb(r, g, b, a)
    local function f(v)
        v = v / 255
        return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
    end
    return {f(r), f(g), f(b), a or 1}
end

-- size of one design pixel on the screen (parts of the width / height)
function D.unit()
    local uy = 1 / 1080
    return uy * g_screenHeight / g_screenWidth, uy
end

function D.setOrigin(x, y, alpha)
    D.ox, D.oy, D.alpha = x, y, alpha
end

-- position on the screen -> design pixels of the panel
function D.toDesign(posX, posY)
    local ux, uy = D.unit()
    return posX / ux - D.ox, (1 - posY) / uy - D.oy
end

local function render(id, x, y, w, h, c, a)
    if id == nil or w <= 0 or h <= 0 then
        return
    end
    local ux, uy = D.unit()
    setOverlayColor(id, c[1], c[2], c[3], (c[4] or 1) * (a or 1) * D.alpha)
    renderOverlay(id, (D.ox + x) * ux, 1 - (D.oy + y + h) * uy, w * ux, h * uy)
end

function D.rect(x, y, w, h, c, a)
    render(D.overlays.pixel, x, y, w, h, c, a)
end

function D.image(name, x, y, w, h, c, a)
    render(D.overlays[name], x, y, w, h, c or {1, 1, 1, 1}, a)
end

function D.disc(cx, cy, r, c, a)
    render(D.overlays.disc, cx - r, cy - r, r * 2, r * 2, c, a)
end

function D.icon(name, cx, cy, size, c, a)
    render(D.overlays[name], cx - size * 0.5, cy - size * 0.5, size, size, c, a)
end

-- rounded rectangle out of quarters of the disc; the parts do not overlap, so translucent colours stay even
function D.round(x, y, w, h, r, c, a)
    local id = D.overlays.disc
    r = math.min(r, w * 0.5, h * 0.5)
    if r < 0.5 or id == nil then
        D.rect(x, y, w, h, c, a)
        return
    end
    D.rect(x + r, y, w - 2 * r, h, c, a)
    D.rect(x, y + r, r, h - 2 * r, c, a)
    D.rect(x + w - r, y + r, r, h - 2 * r, c, a)
    -- (uv: bottom left, top left, bottom right, top right)
    setOverlayUVs(id, 0, 0.5, 0, 1, 0.5, 0.5, 0.5, 1)
    render(id, x, y, r, r, c, a)
    setOverlayUVs(id, 0.5, 0.5, 0.5, 1, 1, 0.5, 1, 1)
    render(id, x + w - r, y, r, r, c, a)
    setOverlayUVs(id, 0, 0, 0, 0.5, 0.5, 0, 0.5, 0.5)
    render(id, x, y + h - r, r, r, c, a)
    setOverlayUVs(id, 0.5, 0, 0.5, 0.5, 1, 0, 1, 0.5)
    render(id, x + w - r, y + h - r, r, r, c, a)
    setOverlayUVs(id, 0, 0, 0, 1, 1, 0, 1, 1)
end

function D.width(size, text, bold)
    local ux, uy = D.unit()
    setTextBold(bold == true)
    local w = getTextWidth(size * uy, text) / ux
    setTextBold(false)
    return w
end

-- y = middle of the capitals; align: "left", "center", "right"
function D.text(x, y, size, text, c, bold, align, a)
    if text == nil or text == "" then
        return
    end
    local ux, uy = D.unit()
    if align == "center" then
        x = x - D.width(size, text, bold) * 0.5
    elseif align == "right" then
        x = x - D.width(size, text, bold)
    end
    setTextBold(bold == true)
    setTextAlignment(RenderText.ALIGN_LEFT)
    setTextColor(c[1], c[2], c[3], (c[4] or 1) * (a or 1) * D.alpha)
    renderText((D.ox + x) * ux, 1 - (D.oy + y + size * 0.36) * uy, size * uy, text)
    setTextBold(false)
    setTextColor(1, 1, 1, 1)
end

-- the characters of an utf-8 text
local function characters(text)
    local list = {}
    for c in string.gmatch(text, "[%z\1-\127\194-\244][\128-\191]*") do
        table.insert(list, c)
    end
    return list
end

-- largest size (not below 75 %) at which the text fits, shortened if even that is too wide
function D.fit(size, text, maxWidth, bold)
    local w = D.width(size, text, bold)
    if w <= maxWidth then
        return size, text
    end
    local small = math.max(size * maxWidth / w, size * 0.75)
    if D.width(small, text, bold) <= maxWidth + 0.5 then
        return small, text
    end
    local list = characters(text)
    while #list > 1 do
        table.remove(list)
        local s = table.concat(list) .. "…"
        if D.width(small, s, bold) <= maxWidth then
            return small, s
        end
    end
    return small, text
end

function D.textFit(x, y, size, text, maxWidth, c, bold, align, a)
    local s, t = D.fit(size, text, maxWidth, bold)
    D.text(x, y, s, t, c, bold, align, a)
end

-- lines of a text; languages without spaces are broken between the characters
function D.wrap(size, text, maxWidth, maxLines)
    local parts = {}
    for word in string.gmatch(text or "", "%S+") do
        if D.width(size, word) > maxWidth * 0.6 then
            for i, c in ipairs(characters(word)) do
                table.insert(parts, {c, i == 1 and #parts > 0})
            end
        else
            table.insert(parts, {word, #parts > 0})
        end
    end
    local lines, line = {}, ""
    for _, p in ipairs(parts) do
        local try = line .. ((p[2] and line ~= "") and " " or "") .. p[1]
        if line ~= "" and D.width(size, try) > maxWidth then
            -- no line starts with a closing mark
            if p[1] == "。" or p[1] == "、" or p[1] == "，" or p[1] == "）" then
                line = try
            else
                table.insert(lines, line)
                line = p[1]
            end
        else
            line = try
        end
    end
    if line ~= "" then
        table.insert(lines, line)
    end
    if maxLines ~= nil and #lines > maxLines then
        for i = #lines, maxLines + 1, -1 do
            lines[i] = nil
        end
        lines[maxLines] = lines[maxLines] .. "…"
    end
    return lines
end

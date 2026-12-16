-- Keikomik: the catalogue is the paged /list, a manga is /komik/<slug>/, a chapter
-- /chapter/<slug>-chapter-<n> and its pages are plain <img> of the kreisnow.web.id cdn (no script, no
-- api). The list links have nested tags in their titles, so the slug is the reliable part there and
-- the title is made from it.

local upperOf = {}
for letter in ("abcdefghijklmnopqrstuvwxyz"):gmatch(".") do
    upperOf[letter] = letter:upper()
end

-- "the-crimson-dragon" -> "The Crimson Dragon", "x--y" -> "X - Y"
local function titleFromSlug(slug)
    local dashes = slug:find("--", 1, true)
    local title = dashes and slug:gsub("%-%-+", "\1") or slug
    title = title:gsub("%-", " ")
    title = title:gsub("%f[^ \1\0]%l", upperOf)
    title = title:gsub("^[ \1]+", ""):gsub("[ \1]+$", "")
    return dashes and (title:gsub("\1", " - ")) or title
end

local function absolute(url)
    return url:find("^https?://") and url or (source.baseUrl .. url)
end

-- the chapters of the info page, oldest first (the page lists the newest first)
local function chapters(body)
    local list, known = {}, {}
    for url in body:gmatch('href="(/chapter/[^"]+)"') do
        if not known[url] then
            known[url] = true
            local number = url:match("%-chapter%-([%w%.%-]+)$")
            list[#list + 1] = {title = number and ("Chapter " .. number) or "Chapter", url = absolute(url)}
        end
    end

    local ordered = {}
    for i = #list, 1, -1 do
        ordered[#ordered + 1] = list[i]
    end
    return ordered
end

function fetchMangaList(update)
    local state = update.state
    state.seen = state.seen or {}

    -- the sitemap lists every manga (the /list page is rendered by a script, the urls are not in it)
    local ok, response = pcall(http.get, source.baseUrl .. "/sitemap.xml", {timeout = 60000})
    if not ok then
        raise("failed", "Couldn't load the sitemap: " .. tostring(response.message))
    end
    log("keikomik sitemap: status", response.status, "bytes", #response.body)

    local list = {titles = {}, urls = {}}
    for slug in response.body:gmatch("<loc>https?://keikomik%.site/komik/([^<]+)</loc>") do
        slug = slug:gsub("/+$", "")
        if slug ~= "" and not state.seen[slug] then
            state.seen[slug] = true
            local url = "/komik/" .. slug .. "/"
            list.urls[#list.urls + 1] = url
            list.titles[#list.titles + 1] = update.knownTitle(url) or titleFromSlug(slug)
        end
    end

    log("keikomik mangas:", #list.urls)
    if #list.urls == 0 then
        raise("parse", "Couldn't find any manga in the sitemap.")
    end

    update.progress(100)
    return list
end

function fetchMangaInfo(url)
    local info, page = common.fetchMangaInfo(url)
    info.chapters = chapters(page.body)
    if #info.chapters == 0 then
        raise("parse", "Couldn't find the chapters of the manga.")
    end
    return info
end

function fetchPageList(chapterUrl)
    local page = http.get(chapterUrl, {timeout = 15000})
    log("keikomik chapter:", chapterUrl, "status:", page.status, "bytes:", #page.body)

    local urls, known = {}, {}
    for imageUrl in page.body:gmatch('<img[^>]-src="(https?://[^"]+)"') do
        -- the pages are on the cdn; the last one is a "coming soon" placeholder of the site
        if imageUrl:find("kreisnow%.web%.id") and not imageUrl:find("img%%20link") and not known[imageUrl] then
            known[imageUrl] = true
            urls[#urls + 1] = imageUrl
        end
    end

    if #urls == 0 then
        raise("parse", "Couldn't read the pages of the chapter.")
    end
    return urls
end

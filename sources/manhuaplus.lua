-- Manhua Plus: a madara site. See the shared madara parser in this file.
-- a madara site. The list comes from the archive html (the theme's own pagination is a POST ajax,
-- which the lua http cannot do): cards .page-item-detail with the title in h3 > a. The chapters are
-- the .wp-manga-chapter rows of the info page and the pages are the .reading-content images.


-- the app resolves a list/chapter url against baseUrl, so those must stay relative; only the pages
-- (fetched by the downloader itself) are absolute.
local function relative(url)
    url = url:gsub("^%s+", ""):gsub("%s+$", "")
    if url:sub(1, #source.baseUrl) == source.baseUrl then
        return url:sub(#source.baseUrl + 1)
    end
    return url
end

local function absolute(url)
    url = url:gsub("^%s+", ""):gsub("%s+$", "")   -- some templates leave a space in front of src
    return url:find("^https?://") and url or (source.baseUrl .. url)
end

local function clean(text)
    return (text:gsub("<[^>]*>", ""):gsub("&amp;", "&"):gsub("&#0?39;", "'"):gsub("&quot;", '"')
                :gsub("&nbsp;", " "):gsub("^%s+", ""):gsub("%s+$", ""))
end

function fetchMangaList(update)
    local state = update.state
    state.seen = state.seen or {}
    local list = {titles = {}, urls = {}}
    local empty = 0

    for page = 1, 400 do
        if update.cancelled() then
            break
        end

        local url = source.baseUrl .. "/manga/?page=" .. page .. "&m_orderby=views"
        local ok, response = pcall(http.get, url, {timeout = 30000})
        if not ok then
            log(source.id, "list page", page, "failed:", response.message)
            break
        end

        local before = #list.urls
        local position = 1
        while true do
            local start_, end_, href = response.body:find('href="([^"]*/manga/[^"]*)"', position)
            if not start_ then
                break
            end
            position = end_ + 1

            local title = ""
            local nextStart, nextEnd, text = response.body:find('<h3[^>]*>%s*<a[^>]*>([^<]+)</a>', end_)
            if nextStart and nextStart - end_ < 800 then
                title = text or ""
                position = nextEnd + 1
            end

            -- the archive links the chapters and the pagination too: keep only /manga/<slug>/
            local slug = href:match("/manga/([^/?&]+)/?$")
            if slug and slug ~= "page" and slug ~= "feed" and not state.seen[slug] then
                state.seen[slug] = true
                title = clean(title)
                list.urls[#list.urls + 1] = "/manga/" .. slug .. "/"
                list.titles[#list.titles + 1] = title ~= "" and title or slug
            end
        end

        log(source.id, "list page", page, "status:", response.status, "new:", #list.urls - before, "total:", #list.urls)
        update.progress(math.min(95, 95 * page // 60))
        if #list.urls == before then
            empty = empty + 1
            if empty >= 2 then
                break
            end
        else
            empty = 0
        end
    end

    if #list.urls == 0 then
        raise("parse", "Couldn't find any manga in the archive.")
    end
    update.progress(100)
    return list
end

local function chapters(body)
    local list, known = {}, {}

    local function add(url, title)
        if url and url ~= "" and not known[url] then
            known[url] = true
            title = clean(title or "")
            list[#list + 1] = {title = title ~= "" and title or "Chapter", url = relative(url)}
        end
    end

    -- the chapter rows: <li class="wp-manga-chapter ...">...<a href="...">Chapter 12</a>...
    for block in body:gmatch('<li[^>]-class="[^"]*wp%-manga%-chapter[^"]*"[^>]*>(.-)</li>') do
        add(block:match('href="([^"]+)"'), block:match('href="[^"]+"[^>]*>(.-)</a>'))
    end
    -- some installs use .chapter-item rows
    if #list == 0 then
        for block in body:gmatch('<[%w]+[^>]-class="[^"]*chapter%-item[^"]*"[^>]*>(.-)</[%w]+>') do
            add(block:match('href="([^"]+)"'), block:match('href="[^"]+"[^>]*>(.-)</a>'))
        end
    end
    -- last resort: only what really is a chapter link - never the whole page
    if #list == 0 then
        for url, inner in body:gmatch('href="([^"]*/chapter%-[^"]*)"[^>]*>(.-)</a>') do
            add(url, inner)
        end
    end

    -- the page lists the newest first, the app wants the oldest first
    local ordered = {}
    for i = #list, 1, -1 do
        ordered[#ordered + 1] = list[i]
    end
    return ordered
end

function fetchMangaInfo(url)
    local info, page = common.fetchMangaInfo(absolute(url))

    info.chapters = chapters(page.body)
    if #info.chapters == 0 then
        raise("parse", "Couldn't find the chapters of the manga.")
    end
    return info
end

-- the reader is the div whose class is reading-content; the page also has a reading-content-wrap
-- wrapper (and the css mentions the class), so take the candidate that actually holds the images.
local function readerView(body)
    local best, start = "", 1
    while true do
        local s, e = body:find('<div[^>]-class="[^"]*reading%-content[^"]*"[^>]*>', start)
        if not s then
            break
        end
        start = e + 1
        local chunk = body:sub(e + 1):match("^(.-)</div>")
        if chunk and chunk:find("<img", 1, true) and #chunk > #best then
            best = chunk
        end
    end
    return best
end

function fetchPageList(chapterUrl)
    local page = http.get(absolute(chapterUrl), {timeout = 30000})
    log(source.id, "chapter:", chapterUrl, "status:", page.status, "bytes:", #page.body)

    local urls, known = {}, {}
    local function add(src)
        if not src then
            return
        end
        src = src:gsub("^%s+", ""):gsub("%s+$", "")
        if src == "" or src:find("^data:") or src:find("loading") or src:find("dflazy") then
            return
        end
        if not known[src] then
            known[src] = true
            urls[#urls + 1] = absolute(src)
        end
    end

    -- madara marks its pages with a class
    for tag in page.body:gmatch("<img[^>]*>") do
        if tag:find("wp%-manga%-chapter%-img") then
            add(tag:match('data%-src="([^"]+)"') or tag:match('src="([^"]+)"'))
        end
    end

    -- other installs: the images of the reader area (the div whose class is reading-content)
    if #urls == 0 then
        local block = readerView(page.body)
        if #block == 0 then
            block = page.body
        end
        for tag in block:gmatch("<img[^>]*>") do
            add(tag:match('data%-src="([^"]+)"') or tag:match('src="([^"]+)"'))
        end
    end

    if #urls == 0 then
        raise("parse", "Couldn't read the pages of the chapter.")
    end
    return urls
end

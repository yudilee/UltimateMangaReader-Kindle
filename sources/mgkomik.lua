-- MG Komik: cards are .manga-card (a[href] + img.manga-cover with the title in alt), the chapters are
-- #chapterList .chapter-list-item a.chapter-link and the pages are .reading-content images.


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

        local url = source.baseUrl .. "/komik/?filter=&order_by=trending&page=" .. page
        local ok, response = pcall(http.get, url, {timeout = 25000})
        if not ok then
            log("mgkomik list page", page, "failed:", response.message)
            break
        end

        local before = #list.urls
        local position = 1
        while true do
            local start_, end_, href = response.body:find('<a[^>]-href="([^"]*/komik/[^"]*)"', position)
            if not start_ then
                break
            end
            position = end_ + 1

            local nextStart, nextEnd, alt = response.body:find('<img[^>]-alt="([^"]*)"', end_)
            local title = ""
            if nextStart and nextStart - end_ < 400 then
                title = alt or ""
                position = nextEnd + 1
            end

            local slug = href:match("/komik/([^/?&]+)/?$")
            if slug and slug ~= "page" and slug ~= "feed" and not state.seen[slug] then
                state.seen[slug] = true
                title = clean(title)
                list.urls[#list.urls + 1] = relative(href)
                list.titles[#list.titles + 1] = title ~= "" and title or (href:match("/komik/([^/]+)") or "Manga")
            end
        end

        log("mgkomik list page", page, "status:", response.status, "new:", #list.urls - before, "total:", #list.urls)
        update.progress(math.min(95, 95 * page // 100))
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
        raise("parse", "Couldn't find any manga on the list pages.")
    end
    update.progress(100)
    return list
end

function fetchMangaInfo(url)
    local info, page = common.fetchMangaInfo(absolute(url))

    local chapters, known = {}, {}
    -- <a href="/komik/<slug>/chapter-08/" class="chapter-link"><span class="chapter-number">...</span></a>
    for chapterUrl, inner in page.body:gmatch('<a[^>]-href="([^"]+)"[^>]-class="[^"]*chapter%-link[^"]*"[^>]*>(.-)</a>') do
        if not known[chapterUrl] then
            known[chapterUrl] = true
            local title = clean(inner:match('<span[^>]*class="[^"]*chapter%-number[^"]*"[^>]*>(.-)</span>') or "")
            if title == "" then
                title = clean(inner)
            end
            chapters[#chapters + 1] = {title = title ~= "" and title or "Chapter", url = relative(chapterUrl)}
        end
    end

    -- the chapter links without the class ordering: fall back to the plain hrefs of the list
    if #chapters == 0 then
        for chapterUrl in page.body:gmatch('href="([^"]*/chapter/[^"]*)"') do
            if not known[chapterUrl] then
                known[chapterUrl] = true
                local number = chapterUrl:match("/chapter/([^/]+)")
                chapters[#chapters + 1] = {title = number and ("Chapter " .. number) or "Chapter", url = relative(chapterUrl)}
            end
        end
    end

    -- the page lists the newest first, the app wants the oldest first
    info.chapters = {}
    for i = #chapters, 1, -1 do
        info.chapters[#info.chapters + 1] = chapters[i]
    end
    if #info.chapters == 0 then
        raise("parse", "Couldn't find the chapters of the manga.")
    end
    return info
end

function fetchPageList(chapterUrl)
    local page = http.get(absolute(chapterUrl), {timeout = 25000})
    log("mgkomik chapter:", chapterUrl, "status:", page.status, "bytes:", #page.body)

    local urls, known = {}, {}
    local block = page.body:match('<div[^>]-class="[^"]*reading%-content[^"]*"[^>]*>(.-)</div>') or page.body
    for tag in block:gmatch("<img[^>]*>") do
        local src = tag:match('src="([^"]+)"')
        if src and not known[src] then
            known[src] = true
            urls[#urls + 1] = absolute(src)
        end
    end

    if #urls == 0 then
        raise("parse", "Couldn't read the pages of the chapter.")
    end
    return urls
end

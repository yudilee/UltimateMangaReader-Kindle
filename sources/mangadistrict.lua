-- Manga District: a madara theme whose manga path is /series/<slug>/. The archive only paginates by
-- /manga/page/N/; the chapters are the /series/<slug>/chapter-<n>/ links and the reader marks the
-- pages with wp-manga-chapter-img.

local function relative(url)
    url = url:gsub("^%s+", ""):gsub("%s+$", "")
    if url:sub(1, #source.baseUrl) == source.baseUrl then
        return url:sub(#source.baseUrl + 1)
    end
    return url
end

local function absolute(url)
    url = url:gsub("^%s+", ""):gsub("%s+$", "")
    return url:find("^https?://") and url or (source.baseUrl .. url)
end

local function clean(text)
    return (text:gsub("<[^>]*>", ""):gsub("&amp;", "&"):gsub("&#0?39;", "'"):gsub("&quot;", '"')
                :gsub("&nbsp;", " "):gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", ""))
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

        local url = source.baseUrl .. "/manga/"
        if page > 1 then
            url = url .. "page/" .. page .. "/"
        end
        local ok, response = pcall(http.get, url, {timeout = 30000})
        if not ok then
            log(source.id, "list page", page, "failed:", response.message)
            break
        end

        local before = #list.urls
        for href, title in response.body:gmatch('href="(https?://[^"]*/series/[^/"]+/?)"[^>]-title="([^"]*)"') do
            local slug = href:match("/series/([^/?&]+)/?$")
            if slug and not state.seen[slug] then
                state.seen[slug] = true
                title = clean(title)
                list.urls[#list.urls + 1] = "/series/" .. slug .. "/"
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

function fetchMangaInfo(url)
    local info, page = common.fetchMangaInfo(absolute(url))

    local list, known = {}, {}
    -- the chapter list lives in #mtp-chapters (the page also has "Read first" / "Latest" buttons
    -- above it); the title is the .mtp-ch-nm span
    local block = page.body:match('id="mtp%-chapters".-<ol[^>]*>(.-)</ol>') or page.body
    for chapterUrl, inner in block:gmatch('href="([^"]*chapter%-[^"]*)"[^>]*>(.-)</a>') do
        local slug = chapterUrl:match("/series/[^/]+/(chapter%-[^/]+)/?$")
        if slug and not known[chapterUrl] then
            known[chapterUrl] = true
            local title = inner:match('<span[^>]-class="[^"]*mtp%-ch%-nm[^"]*"[^>]*>(.-)</span>') or inner
            title = clean(title)
            if title == "" then
                title = "Chapter " .. slug:gsub("chapter%-", "")
            end
            list[#list + 1] = {title = title, url = relative(chapterUrl)}
        end
    end

    -- the page lists the newest first, the app wants the oldest first
    local ordered = {}
    for i = #list, 1, -1 do
        ordered[#ordered + 1] = list[i]
    end
    info.chapters = ordered
    if #info.chapters == 0 then
        raise("parse", "Couldn't find the chapters of the manga.")
    end
    return info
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

    for tag in page.body:gmatch("<img[^>]*>") do
        if tag:find("wp%-manga%-chapter%-img") then
            add(tag:match('data%-src="([^"]+)"') or tag:match('data%-lazy%-src="([^"]+)"') or tag:match('src="([^"]+)"'))
        end
    end
    if #urls == 0 then
        local block = page.body:match('<div[^>]-class="[^"]*reading%-content[^"]*"[^>]*>(.-)</div>') or page.body
        for tag in block:gmatch("<img[^>]*>") do
            add(tag:match('data%-src="([^"]+)"') or tag:match('src="([^"]+)"'))
        end
    end

    if #urls == 0 then
        raise("parse", "Couldn't read the pages of the chapter.")
    end
    return urls
end

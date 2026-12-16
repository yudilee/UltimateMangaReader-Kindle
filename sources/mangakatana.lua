-- MangaKatana: the directory at /manga?page=N is the list (h3.title links), the chapters come from the
-- manga page (table rows of /manga/<slug>.<id>/c<num> links) and the pages from the "var thzq = [...]"
-- array of the chapter page - the <img> tags there are filled by script, the array has the urls.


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

local function slugTitle(url)
    local slug = url:match("/manga/(.+)$") or url
    slug = slug:gsub("%.%d+$", ""):gsub("%-", " ")
    return (slug:gsub("^%l", string.upper))
end

local function chapters(body)
    local list, known = {}, {}
    for url, title in body:gmatch('href="([^"]*/manga/[^"]+/c[^"]+)"[^>]*>([^<]-)</a>') do
        if not known[url] then
            known[url] = true
            title = title:gsub("^%s+", ""):gsub("%s+$", "")
            list[#list + 1] = {title = title ~= "" and title or slugTitle(url), url = relative(url)}
        end
    end
    -- a few pages only link the chapters without text
    if #list == 0 then
        for url in body:gmatch('href="([^"]*/manga/[^"]+/c[^"]+)"') do
            if not known[url] then
                known[url] = true
                local number = url:match("/c([%w%.%-]+)$")
                list[#list + 1] = {title = number and ("Chapter " .. number) or "Chapter", url = relative(url)}
            end
        end
    end

    -- the page lists the newest first, the app wants the oldest first
    local ordered = {}
    for i = #list, 1, -1 do
        ordered[#ordered + 1] = list[i]
    end
    return ordered
end

function fetchMangaList(update)
    local state = update.state
    state.seen = state.seen or {}
    local list = {titles = {}, urls = {}}

    local function add(url, title)
        url = relative(url)
        -- only the manga itself: /manga/<slug>.<id> (the page links its chapters too)
        if not url:match("/manga/[^/]+%.[%d]+/?$") then
            return
        end
        if not state.seen[url] then
            state.seen[url] = true
            list.urls[#list.urls + 1] = url
            list.titles[#list.titles + 1] = (title and title ~= "") and title or slugTitle(url)
        end
    end

    local empty = 0
    for page = 1, 400 do
        if update.cancelled() then
            break
        end

        local ok, response = pcall(http.get, source.baseUrl .. "/manga?page=" .. page, {timeout = 25000})
        if not ok then
            log("mangakatana list page", page, "failed:", response.message)
            break
        end

        local before = #list.urls
        for url, title in response.body:gmatch('<h3 class="title">%s*<a href="([^"]*/manga/[^"]+)"[^>]*>%s*([^<]-)%s*</a>') do
            add(url, title)
        end
        if #list.urls == before then
            -- the markup differs on some pages: keep the links, make the titles from the slugs
            for url in response.body:gmatch('href="([^"]*/manga/[^"/]+%.[%d]+)"') do
                add(url, nil)
            end
        end

        log("mangakatana list page", page, "status:", response.status, "new:", #list.urls - before, "total:", #list.urls)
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
        raise("parse", "Couldn't find any manga in the directory.")
    end
    update.progress(100)
    return list
end

function fetchMangaInfo(url)
    local info, page = common.fetchMangaInfo(absolute(url))
    info.chapters = chapters(page.body)
    if #info.chapters == 0 then
        raise("parse", "Couldn't find the chapters of the manga.")
    end
    return info
end

function fetchPageList(chapterUrl)
    local page = http.get(absolute(chapterUrl), {timeout = 25000})
    log("mangakatana chapter:", chapterUrl, "status:", page.status, "bytes:", #page.body)

    local urls, known = {}, {}
    -- thzq is the page list, ytaw is the same on some pages
    for _, name in ipairs({"thzq", "ytaw"}) do
        local array = page.body:match(name .. "%s*=%s*(%b[])")
        if array then
            for url in array:gmatch("'([^']+)'") do
                if not known[url] then
                    known[url] = true
                    urls[#urls + 1] = absolute(url)
                end
            end
        end
        if #urls > 0 then
            break
        end
    end

    if #urls == 0 then
        log("mangakatana: no thzq array, first 200 bytes:", string.sub(page.body, 1, 200))
        raise("parse", "Couldn't read the pages of the chapter.")
    end
    return urls
end

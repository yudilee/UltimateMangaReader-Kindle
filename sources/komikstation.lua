-- Komik Station: the "mangathemesia" theme. Cards are .bsx (a[href] with the title in a[title]), the
-- chapters are #chapterlist (or .bxcl/.cl) links and the pages are the #readerarea images, which are
-- lazy (data-lazy-src/data-src first, src last).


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

local function imageOf(tag)
    return tag:match('data%-lazy%-src="([^"]+)"') or tag:match('data%-src="([^"]+)"')
        or tag:match('data%-cfsrc="([^"]+)"') or tag:match('src="([^"]+)"')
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

        local ok, response = pcall(http.get, source.baseUrl .. "/manga?page=" .. page, {timeout = 25000})
        if not ok then
            log("komikstation list page", page, "failed:", response.message)
            break
        end

        local before = #list.urls
        -- the card link carries the title: <a href="/manga/slug/" title="Title">
        for href, title in response.body:gmatch('href="([^"]*/manga/[^"]*)"[^>]-title="([^"]*)"') do
            -- chapters and pagination share the path: keep only /manga/<slug>/
            local slug = href:match("/manga/([^/?&]+)/?$")
            if slug and slug ~= "page" and slug ~= "feed" and not state.seen[slug] then
                state.seen[slug] = true
                title = clean(title)
                list.urls[#list.urls + 1] = "/manga/" .. slug .. "/"
                list.titles[#list.titles + 1] = title ~= "" and title or slug
            end
        end

        log("komikstation list page", page, "status:", response.status, "new:", #list.urls - before, "total:", #list.urls)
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
        raise("parse", "Couldn't find any manga on the list pages.")
    end
    update.progress(100)
    return list
end

function fetchMangaInfo(url)
    local info, page = common.fetchMangaInfo(absolute(url))

    local list, known = {}, {}
    local body = page.body

    local function add(chapterUrl, title)
        -- the lists carry ads that look like chapters (klikcdn.com/ddl?...) - a chapter is on the site
        if chapterUrl and chapterUrl ~= "" and relative(chapterUrl):find("^https?://") then
            chapterUrl = nil
        end
        if chapterUrl and chapterUrl ~= "" and not known[chapterUrl] then
            known[chapterUrl] = true
            title = clean(title or "")
            list[#list + 1] = {title = title ~= "" and title or "Chapter", url = relative(chapterUrl)}
        end
    end

    -- mangathemesia: the #chapterlist rows, the title in a .chapternum span
    local block = body:match('id="chapterlist"(.-)</ul>')
        or body:match('class="bxcl"(.-)</ul>')
        or body:match('class="cl"(.-)</ul>')
    if block then
        for chapterUrl, inner in block:gmatch('href="([^"]+)"[^>]*>(.-)</a>') do
            add(chapterUrl, inner:match('<span[^>]-class="[^"]*chapternum[^"]*"[^>]*>(.-)</span>') or inner)
        end
    end

    -- only links whose text is a chapter: never the whole page
    if #list == 0 then
        for chapterUrl, inner in body:gmatch('href="([^"]+)"[^>]*>(.-)</a>') do
            local title = clean(inner:match('<span[^>]-class="[^"]*chapternum[^"]*"[^>]*>(.-)</span>') or inner)
            if title:match("^Chapter") then
                add(chapterUrl, title)
            end
        end
    end

    -- the page lists the newest first, the app wants the oldest first
    info.chapters = {}
    for i = #list, 1, -1 do
        info.chapters[#info.chapters + 1] = list[i]
    end
    if #info.chapters == 0 then
        raise("parse", "Couldn't find the chapters of the manga.")
    end
    return info
end

function fetchPageList(chapterUrl)
    local page = http.get(absolute(chapterUrl), {timeout = 25000})
    log(source.id, "chapter:", chapterUrl, "status:", page.status, "bytes:", #page.body)

    local urls, known = {}, {}
    local function scan(html)
        for tag in html:gmatch("<img[^>]*>") do
            local src = imageOf(tag)
            if src and not src:find("^data:") and not known[src] then
                known[src] = true
                urls[#urls + 1] = absolute(src)
            end
        end
    end

    -- the reader area first (the theme marks it #readerarea), the whole page as a fallback: the
    -- block can end before the images when a theme nests divs differently
    local block = page.body:match('id="readerarea"(.-)</div>%s*</div>')
    if block then
        scan(block)
    end
    if #urls == 0 then
        scan(page.body)
    end

    if #urls == 0 then
        raise("parse", "Couldn't read the pages of the chapter.")
    end
    return urls
end

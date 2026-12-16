-- The "komikindo" theme (bacakomik.my, komikindo.ch): plain html. The list is /daftar-*/page/N/,
-- each card is div.animepost with a[href /komik/<slug>/ title="Komik <name>"], the chapters are the
-- #chapter_list rows and the pages are the images whose alt says "Chapter" (the site lazy-loads them).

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

-- komikindo.ch links its chapters to a mirror host (komikindo.sh): the path is the same on both,
-- and the app resolves what it is given against baseUrl, so keep only the path
local function pathOf(url)
    return url:match("^https?://[^/]+(/.*)$") or url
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

        local url = source.baseUrl .. "/daftar-" .. LIST_DIR .. "/"
        if page > 1 then
            url = url .. "page/" .. page .. "/"
        end
        local ok, response = pcall(http.get, url, {timeout = 30000})
        if not ok then
            log(source.id, "list page", page, "failed:", response.message)
            break
        end

        local before = #list.urls
        for href, title in response.body:gmatch('<a[^>]-href="(https?://[^"]*/komik/[^"]*)"[^>]-title="([^"]*)"') do
            -- only the manga itself: /komik/<slug>/ (the page also links chapters)
            local slug = href:match("/komik/([^/?&]+)/?$")
            if slug and not state.seen[slug] then
                state.seen[slug] = true
                title = clean(title):gsub("^Komik%s+", "")
                list.urls[#list.urls + 1] = "/komik/" .. slug .. "/"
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
        raise("parse", "Couldn't find any manga on the list pages.")
    end
    update.progress(100)
    return list
end

function fetchMangaInfo(url)
    local info, page = common.fetchMangaInfo(absolute(url))

    local list, known = {}, {}
    local block = page.body:match('id="chapter_list"(.-)</ul>') or page.body
    for chapterUrl, inner in block:gmatch('href="([^"]+)"[^>]*>(.-)</a>') do
        -- the entry is "Chapter <chapter> 12 </chapter>" - the tags come off with the text
        local title = clean(inner)
        if title ~= "" and not known[chapterUrl] then
            known[chapterUrl] = true
            list[#list + 1] = {title = title, url = relative(pathOf(chapterUrl))}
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
    local page = http.get(absolute(chapterUrl), {timeout = 30000})
    log(source.id, "chapter:", chapterUrl, "status:", page.status, "bytes:", #page.body)

    local urls, known = {}, {}
    for tag in page.body:gmatch("<img[^>]*>") do
        local alt = tag:match('alt="([^"]*)"') or ""
        if alt:find("Chapter") then
            -- the lazy placeholder has a data: url in src and the real one in data-lazy-src/onError;
            -- a plain src that is not data: is the page
            local src = tag:match('data%-lazy%-src="([^"]+)"') or tag:match('data%-src="([^"]+)"')
            if not src then
                local s = tag:match('src="([^"]+)"')
                if s and not s:find("^data:") then
                    src = s
                end
            end
            if src and not src:find("^data:") and not known[src] then
                known[src] = true
                urls[#urls + 1] = absolute(src)
            end
        end
    end

    if #urls == 0 then
        raise("parse", "Couldn't read the pages of the chapter.")
    end
    return urls
end

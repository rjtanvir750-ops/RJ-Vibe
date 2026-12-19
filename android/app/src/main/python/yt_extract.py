import json


def _base_options(cookie_header=None):
    options = {
        "quiet": True,
        "no_warnings": True,
        "skip_download": True,
        "no_color": True,
    }
    if cookie_header:
        options["http_headers"] = {"Cookie": cookie_header}
    return options


def extract(url, cookie_header=None):
    """Extract downloadable stream info + metadata for a page/video URL.
    Returns a JSON string: {title, duration, formats: [...], metadata} or {error}.
    """
    try:
        import yt_dlp

        options = _base_options(cookie_header)
        options.update({
            "noplaylist": True,
            "format": "bestvideo*+bestaudio/best",
        })
        with yt_dlp.YoutubeDL(options) as ydl:
            info = ydl.extract_info(url, download=False)
        if not info:
            return json.dumps({"error": "no info"})

        formats = []
        for f in info.get("formats") or []:
            furl = f.get("url")
            if not furl:
                continue
            formats.append(
                {
                    "url": furl,
                    "ext": f.get("ext"),
                    "width": f.get("width"),
                    "height": f.get("height"),
                    "vcodec": f.get("vcodec"),
                    "acodec": f.get("acodec"),
                    "protocol": f.get("protocol"),
                    "filesize": f.get("filesize") or f.get("filesize_approx"),
                    "format_note": f.get("format_note"),
                    "tbr": f.get("tbr"),
                    "fps": f.get("fps"),
                    "headers": f.get("http_headers") or {},
                }
            )
        return json.dumps(
            {
                "title": info.get("title"),
                "duration": info.get("duration"),
                "is_live": bool(info.get("is_live")),
                "formats": formats,
                # Metadata for the player's "about" section.
                "view_count": info.get("view_count") or 0,
                "like_count": info.get("like_count") or 0,
                "comment_count": info.get("comment_count") or 0,
                "upload_date": info.get("upload_date") or "",
                "uploader": info.get("uploader") or info.get("channel") or "",
                "uploader_id": info.get("uploader_id") or info.get("channel_id") or "",
                "channel_follower_count": info.get("channel_follower_count") or 0,
                "thumbnail": info.get("thumbnail") or "",
                "webpage_url": info.get("webpage_url") or url,
                "description": (info.get("description") or "")[:2000],
            }
        )
    except Exception as e:
        return json.dumps({"error": str(e)[:400]})


def playlist(url, cookie_header=None, limit=100):
    """Lists the items of a playlist / channel / album URL (fast, flat)."""
    try:
        import yt_dlp

        options = _base_options(cookie_header)
        options.update({
            "extract_flat": "in_playlist",
            "playlistend": int(limit),
            "ignoreerrors": True,
        })
        with yt_dlp.YoutubeDL(options) as ydl:
            info = ydl.extract_info(url, download=False)
        if not info:
            return json.dumps({"error": "no info"})

        entries = []
        for e in info.get("entries") or []:
            if not e:
                continue
            eid = e.get("id") or ""
            eurl = e.get("url") or e.get("webpage_url") or ""
            if eurl and not eurl.startswith("http"):
                # Flat entries may hold only an id.
                eurl = "https://www.youtube.com/watch?v=" + eurl
            thumbs = e.get("thumbnails") or []
            thumb = e.get("thumbnail") or (thumbs[-1].get("url") if thumbs else "")
            entries.append({
                "id": eid,
                "title": e.get("title") or "",
                "url": eurl,
                "duration": e.get("duration") or 0,
                "uploader": e.get("uploader") or e.get("channel") or "",
                "thumbnail": thumb or "",
            })
        return json.dumps({
            "title": info.get("title") or "",
            "count": len(entries),
            "entries": entries,
        })
    except Exception as e:
        return json.dumps({"error": str(e)[:400]})


def search(query, cookie_header=None, limit=20):
    """YouTube search via yt-dlp (fallback when youtube_explode is blocked)."""
    try:
        import yt_dlp

        options = _base_options(cookie_header)
        options.update({
            "extract_flat": "in_playlist",
            "playlistend": int(limit),
            "ignoreerrors": True,
            "noplaylist": True,
        })
        target = "ytsearch%d:%s" % (int(limit), query)
        with yt_dlp.YoutubeDL(options) as ydl:
            info = ydl.extract_info(target, download=False)
        if not info:
            return json.dumps({"error": "no info"})
        entries = []
        for e in info.get("entries") or []:
            if not e:
                continue
            eid = e.get("id") or ""
            eurl = e.get("url") or e.get("webpage_url") or ""
            if eurl and not eurl.startswith("http"):
                eurl = "https://www.youtube.com/watch?v=" + eurl
            thumbs = e.get("thumbnails") or []
            thumb = e.get("thumbnail") or (thumbs[-1].get("url") if thumbs else "")
            if eid and not thumb:
                thumb = "https://i.ytimg.com/vi/%s/hqdefault.jpg" % eid
            entries.append({
                "id": eid,
                "title": e.get("title") or "",
                "url": eurl,
                "duration": e.get("duration") or 0,
                "uploader": e.get("uploader") or e.get("channel") or "",
                "thumbnail": thumb or "",
                "view_count": e.get("view_count") or 0,
            })
        return json.dumps({"count": len(entries), "entries": entries})
    except Exception as e:
        return json.dumps({"error": str(e)[:400]})


def comments(url, cookie_header=None, limit=5):
    """Fetches the top comments of a video (best effort, YouTube)."""
    try:
        import yt_dlp

        options = _base_options(cookie_header)
        options.update({
            "getcomments": True,
            "extractor_args": {
                "youtube": {
                    "comment_sort": ["top"],
                    "max_comments": [str(int(limit))],
                }
            },
        })
        with yt_dlp.YoutubeDL(options) as ydl:
            info = ydl.extract_info(url, download=False) or {}
        raw = info.get("comments") or []
        out = []
        for c in raw[: int(limit)]:
            if not c:
                continue
            out.append({
                "author": c.get("author") or "",
                "text": (c.get("text") or "")[:600],
                "likes": c.get("like_count") or 0,
            })
        return json.dumps({
            "count": info.get("comment_count") or 0,
            "comments": out,
        })
    except Exception as e:
        return json.dumps({"error": str(e)[:400]})

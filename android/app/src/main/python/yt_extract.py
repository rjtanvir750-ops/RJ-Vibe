import json


def extract(url, cookie_header=None):
    """Extract downloadable stream info for a page/video URL with yt-dlp.
    Returns a JSON string: {title, duration, formats: [...]} or {error}.
    """
    try:
        import yt_dlp

        options = {
            "quiet": True,
            "no_warnings": True,
            "noplaylist": True,
            "skip_download": True,
            "no_color": True,
            "format": "bestvideo*+bestaudio/best",
        }
        if cookie_header:
            options["http_headers"] = {"Cookie": cookie_header}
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
            }
        )
    except Exception as e:
        return json.dumps({"error": str(e)[:400]})

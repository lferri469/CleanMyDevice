#!/usr/bin/python3
"""Read-only, bounded file search for CleanMyDevice's explicit admin-search option."""
import base64
import json
import os
import stat
import sys
import unicodedata


IMAGE = {"jpg", "jpeg", "png", "gif", "heic", "heif", "tif", "tiff", "webp", "bmp", "svg", "raw", "dng"}
VIDEO = {"mp4", "mov", "m4v", "avi", "mkv", "wmv", "webm", "3gp"}
AUDIO = {"mp3", "m4a", "aac", "wav", "aiff", "flac", "ogg", "opus"}
DOCUMENT = {"pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "rtf", "txt", "md", "pages", "numbers", "key", "odt", "csv"}
ARCHIVE = {"zip", "rar", "7z", "tar", "gz", "bz2", "xz"}
CODE = {"swift", "py", "js", "ts", "jsx", "tsx", "html", "css", "json", "xml", "sh", "sql", "c", "cc", "cpp", "h", "hpp", "rb", "go", "rs", "java", "php"}
INSTALLER = {"pkg", "mpkg", "dmg", "iso", "ipa", "appx", "msi", "exe"}
KNOWN = IMAGE | VIDEO | AUDIO | DOCUMENT | ARCHIVE | CODE | INSTALLER
BY_TYPE = {"images": IMAGE, "videos": VIDEO, "audio": AUDIO, "documents": DOCUMENT,
           "archives": ARCHIVE, "code": CODE, "installers": INSTALLER}


def fold(value):
    value = unicodedata.normalize("NFD", value.casefold())
    return "".join(char for char in value if unicodedata.category(char) != "Mn")


def size_matches(target, size):
    if target == "under10MB":
        return size < 10_000_000
    if target == "from10To100MB":
        return 10_000_000 <= size < 100_000_000
    if target == "from100MBTo1GB":
        return 100_000_000 <= size < 1_000_000_000
    if target == "from1To10GB":
        return 1_000_000_000 <= size < 10_000_000_000
    if target == "over10GB":
        return size >= 10_000_000_000
    return True


def scan_trash(request):
    roots = request.get("roots", [])
    max_items = min(max(1, int(request.get("maxItems", 20000))), 20000)
    max_entries = min(max(1, int(request.get("maxEntries", 300000))), 300000)
    cancel_path = request.get("cancelPath", "")
    unreadable = 0
    unreadable_roots = set()
    scanned = 0
    truncated = False
    cancelled = False
    items = []

    def onerror(error):
        nonlocal unreadable
        unreadable += 1
        failed_path = getattr(error, "filename", None)
        if failed_path:
            unreadable_roots.add(os.path.abspath(failed_path))

    for trash_root in roots:
        root = os.path.abspath(trash_root)
        if not os.path.isdir(root):
            try:
                os.stat(root)
            except PermissionError:
                unreadable += 1
                unreadable_roots.add(root)
            except OSError:
                pass
            continue
        for directory, dirs, files in os.walk(root, topdown=True, followlinks=False, onerror=onerror):
            dirs[:] = [name for name in dirs if not os.path.islink(os.path.join(directory, name))]
            scanned += 1
            if scanned > max_entries:
                truncated = True
                break
            for name in files:
                if scanned % 250 == 0 and cancel_path and os.path.exists(cancel_path):
                    cancelled = True
                    break
                scanned += 1
                if scanned > max_entries:
                    truncated = True
                    break
                if name == ".DS_Store":
                    continue
                path = os.path.join(directory, name)
                try:
                    details = os.stat(path, follow_symlinks=False)
                except OSError:
                    unreadable += 1
                    unreadable_roots.add(root)
                    continue
                if not stat.S_ISREG(details.st_mode):
                    continue
                items.append({"path": path, "name": name,
                              "root": root,
                              "size": getattr(details, "st_blocks", 0) * 512 or details.st_size})
                if len(items) >= max_items:
                    truncated = True
                    break
            if truncated or cancelled:
                break
        if truncated or cancelled:
            break

    print(json.dumps({"items": items, "scannedEntries": min(scanned, max_entries),
                      "unreadableFolders": unreadable, "unreadableRoots": sorted(unreadable_roots),
                      "truncated": truncated,
                      "cancelled": cancelled}, ensure_ascii=False, separators=(",", ":")))


def main():
    request = json.loads(base64.b64decode(sys.argv[1]).decode("utf-8"))
    if request.get("mode") == "trash":
        scan_trash(request)
        return
    root = os.path.abspath(request["root"])
    if not os.path.isdir(root):
        print(json.dumps({"error": "La cartella scelta non è disponibile."}))
        return

    needle = fold(request.get("name", "").strip())
    match_mode = request.get("nameMatch", "contains")
    file_type = request.get("fileType", "any")
    size_target = request.get("sizeTarget", "any")
    include_hidden = bool(request.get("includeHidden", False))
    max_results = min(max(1, int(request.get("maxResults", 1000))), 1000)
    max_entries = min(max(1, int(request.get("maxEntries", 300000))), 300000)
    cancel_path = request.get("cancelPath", "")
    unreadable = 0
    scanned = 0
    truncated = False
    cancelled = False
    items = []

    def onerror(_error):
        nonlocal unreadable
        unreadable += 1

    for directory, dirs, files in os.walk(root, topdown=True, followlinks=False, onerror=onerror):
        scanned += 1
        if scanned > max_entries:
            truncated = True
            break
        dirs[:] = [name for name in dirs if not os.path.islink(os.path.join(directory, name))
                   and (include_hidden or not name.startswith("."))]
        for name in files:
            if scanned % 250 == 0 and cancel_path and os.path.exists(cancel_path):
                cancelled = True
                break
            scanned += 1
            if scanned > max_entries:
                truncated = True
                break
            if not include_hidden and name.startswith("."):
                continue
            path = os.path.join(directory, name)
            try:
                details = os.stat(path, follow_symlinks=False)
            except OSError:
                unreadable += 1
                continue
            if not stat.S_ISREG(details.st_mode):
                continue
            if needle:
                folded = fold(name)
                if match_mode == "startsWith" and not folded.startswith(needle):
                    continue
                if match_mode == "endsWith" and not folded.endswith(needle):
                    continue
                if match_mode == "contains" and needle not in folded:
                    continue
            ext = os.path.splitext(name)[1][1:].lower()
            if file_type in BY_TYPE and ext not in BY_TYPE[file_type]:
                continue
            if file_type == "other" and ext in KNOWN:
                continue
            size = getattr(details, "st_blocks", 0) * 512 or details.st_size
            if not size_matches(size_target, size):
                continue
            items.append({"path": path, "name": name, "size": size, "parent": directory})
            if len(items) > max_results:
                items.pop()
                truncated = True
        if truncated or cancelled:
            break

    items.sort(key=lambda item: (-item["size"], item["name"].casefold()))
    result = {"items": items, "scannedEntries": min(scanned, max_entries),
              "unreadableFolders": unreadable, "truncated": truncated,
              "cancelled": cancelled}
    if unreadable and not items:
        result["error"] = "Non è stato possibile leggere le cartelle selezionate. Controlla Accesso completo al disco nelle impostazioni di macOS."
    print(json.dumps(result, ensure_ascii=False, separators=(",", ":")))


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        print(json.dumps({"error": str(error)}, ensure_ascii=False))

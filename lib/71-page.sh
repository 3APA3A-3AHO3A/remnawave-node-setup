# ##########################################################################
#  СТРАНИЦА САЙТА
#  Простая страница для нового сервера, пока владелец не положил свою:
#  несколько макетов, тексты и оформление выбираются случайно
# ##########################################################################

page_pick() {   # случайный из аргументов
    local a=("$@")
    printf '%s' "${a[RANDOM % $#]}"
}

page_css() {
    local hue=$((RANDOM % 360)) bg fg
    if ((RANDOM % 3)); then bg="hsl($hue 25% 97%)"; fg="hsl($hue 25% 16%)"; else bg="hsl($hue 18% 12%)"; fg="hsl($hue 15% 88%)"; fi
    cat <<EOF
body{margin:0;background:$bg;color:$fg;font:$((16 + RANDOM % 3))px/1.$((5 + RANDOM % 3)) $(page_pick "system-ui,sans-serif" "Georgia,serif" "Verdana,sans-serif" "'Trebuchet MS',sans-serif" "'Segoe UI',Roboto,sans-serif")}
main{max-width:$((560 + RANDOM % 9 * 40))px;margin:0 auto;padding:$((8 + RANDOM % 9))vh 24px}
h1{font-size:$(page_pick 1.8 2 2.2 2.6 3)rem;line-height:1.2;color:hsl($hue $((40 + RANDOM % 35))% 48%)}
a{color:inherit}
footer{margin-top:$((2 + RANDOM % 4))rem;font-size:.85em;opacity:.7}
EOF
    return 0
}

# $1 — имя сайта. Ссылок наружу и чужих названий на странице нет.
page_render() {
    local host="$1" name year title body
    [[ "$host" =~ ^[A-Za-z0-9.-]+$ ]] || host="localhost"
    name="${host#www.}"
    year=$(date +%Y)
    case $((RANDOM % 5)) in
        0)  title=$(page_pick "Coming soon" "Under construction" "New site on the way" "We are getting ready")
            body="<h1>$title</h1>
<p>$(page_pick "This site is being prepared. Please check back later." "We are working on something new here." "The new version of $name will open soon.")</p>" ;;
        1)  title="$name"
            body="<h1>$(page_pick "Notes" "Notebook" "Short notes" "Journal")</h1>
<article><h2>$(page_pick "First entry" "Hello" "A fresh start")</h2>
<p>$(page_pick "A place for short notes about everyday things. More to follow." "I plan to write here from time to time, mostly for myself." "Starting small: one page and a few ideas.")</p></article>" ;;
        2)  title="$name"
            body="<h1>$name</h1>
<p>$(page_pick "Personal page." "Home page." "A small personal site.")</p>
<ul><li>$(page_pick "About — in progress" "About me — soon")</li><li>$(page_pick "Projects — soon" "Photos — later" "Archive — empty for now")</li></ul>" ;;
        3)  title=$(page_pick "Reading list" "Bookshelf" "Things to read")
            body="<h1>$title</h1>
<p>$(page_pick "A short list that grows slowly." "What is on the table this season.")</p>
<ol><li>$(page_pick "A book on gardening" "A cookbook from the library" "An old travel guide")</li><li>$(page_pick "Short stories" "A history of maps" "Letters and diaries")</li><li>$(page_pick "Something about birds" "A manual on woodworking" "Poems")</li></ol>" ;;
        4)  title=$(page_pick "Maintenance" "Back soon" "Scheduled work")
            body="<h1>$title</h1>
<p>$(page_pick "The site is temporarily unavailable while we update it." "We are making some changes. Thank you for your patience.")</p>" ;;
    esac
    cat <<EOF
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>$title</title>
<style>
$(page_css)
</style>
</head>
<body>
<main>
$body
$( ((RANDOM % 2)) && printf '<footer>%s %s</footer>' "$(page_pick "&copy;" "©")" "$year $name")
</main>
</body>
</html>
EOF
    return 0
}

# Уже лежащую страницу не трогаем: это сайт владельца или файлы с панели
page_install() {
    [[ -e "$STUB_ROOT/index.html" ]] && return 0
    install -d -m 755 "$STUB_ROOT" || return 1
    page_render "${STUB_NAMES%% *}" > "$STUB_ROOT/index.html" || return 1
    chmod 644 "$STUB_ROOT/index.html"
    return 0
}

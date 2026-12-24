#!/bin/bash
# Manda a versão mais recente do jogo para a página do itch.io.
#   ./publicar.sh usuario/fundo     na primeira vez
#   ./publicar.sh                   depois disso
# Se nada estiver mexido na pasta, baixa antes o que houver de novo no GitHub.
# Quem já tem o link e a senha da página não precisa de nada novo.
set -e
cd "$(dirname "$0")"

pare() { echo "$1" >&2; exit 1; }

PAGINA="${1:-$(cat .itch 2>/dev/null || true)}"
[[ "$PAGINA" == */* ]] || pare "Diga qual é a página: ./publicar.sh usuario/fundo"

if [ -z "$(git status --porcelain --untracked-files=no)" ]; then
    git pull --ff-only || echo "Não deu para baixar do GitHub. Publicando o que está nesta pasta."
else
    echo "Há mudanças sem commit. Publicando o que está nesta pasta."
fi

# Godot: a do terminal, ou a da Steam. Outra: GODOT=/caminho ./publicar.sh
if [ -z "$GODOT" ]; then
    GODOT="$(command -v godot || true)"
fi
if [ -z "$GODOT" ]; then
    for pasta in "$HOME/.local/share/Steam" "$HOME/.steam/steam" "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"; do
        GODOT="$(find "$pasta/steamapps/common/Godot Engine" -maxdepth 1 -type f -iname 'godot*' -perm -u+x 2>/dev/null | head -1)"
        [ -n "$GODOT" ] && break
    done
fi
[ -x "$GODOT" ] || pare "Não achei a Godot. Rode assim: GODOT=/caminho/da/godot ./publicar.sh"

# butler: o programa do itch.io que envia só o que mudou.
BUTLER="$(command -v butler || true)"
if [ -z "$BUTLER" ]; then
    BUTLER="$HOME/.local/share/butler/butler"
    if [ ! -x "$BUTLER" ]; then
        echo "Baixando o butler, do itch.io..."
        mkdir -p "$(dirname "$BUTLER")"
        curl -fL -o /tmp/butler.zip https://broth.itch.zone/butler/linux-amd64/LATEST/archive/default
        unzip -qo /tmp/butler.zip -d "$(dirname "$BUTLER")"
        chmod +x "$BUTLER"
    fi
fi
# Só abre o navegador na primeira vez.
"$BUTLER" login

mkdir -p outputs/linux outputs/windows
rm -f outputs/linux/Fundo.x86_64 outputs/windows/Fundo.exe
echo "Preparando o jogo..."
"$GODOT" --headless --path jogo --import > /tmp/fundo-exportar.log 2>&1 || true
"$GODOT" --headless --path jogo --export-release Linux ../outputs/linux/Fundo.x86_64 >> /tmp/fundo-exportar.log 2>&1 || true
"$GODOT" --headless --path jogo --export-release Windows ../outputs/windows/Fundo.exe >> /tmp/fundo-exportar.log 2>&1 || true
# Sem os dois prontos, a página fica como está.
[ -s outputs/linux/Fundo.x86_64 ] && [ -s outputs/windows/Fundo.exe ] || pare "A Godot não gerou o jogo. O motivo está em /tmp/fundo-exportar.log"
cp outputs/linux/*.txt outputs/windows/

VERSAO="$(date +%Y.%m.%d)-$(git rev-parse --short HEAD)"
"$BUTLER" push outputs/linux "$PAGINA:linux" --userversion "$VERSAO"
"$BUTLER" push outputs/windows "$PAGINA:windows" --userversion "$VERSAO"
echo "$PAGINA" > .itch
echo "Pronto. A página está com a versão $VERSAO."

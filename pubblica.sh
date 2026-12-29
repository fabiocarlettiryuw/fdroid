#!/bin/bash
# Mette nel catalogo F-Droid l'ultima versione di Ascoltario e, dopo la tua conferma, lo pubblica su GitHub.
# Si può rilanciare quando serve: la chiave e gli APK già pubblicati non vengono mai cambiati.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

utente=fabiocarlettiryuw
app=ascoltario
id=io.github.fabiocarlettiryuw.ascoltario
sito="https://$utente.github.io/fdroid"
segreti="$HOME/.config/catalogo-fdroid"
chiave="$segreti/catalogo.p12"

fermo() { echo; echo "MI FERMO: $*" >&2; exit 1; }
passo() { echo; echo "== $*"; }

passo "1. Programmi"
mancano=()
command -v fdroid >/dev/null || mancano+=(fdroidserver)
command -v apksigner >/dev/null || mancano+=(apksigner)
command -v curl >/dev/null || mancano+=(curl)
command -v git >/dev/null || mancano+=(git)
command -v gh >/dev/null || mancano+=(gh)
[ -x /usr/lib/jvm/default-java/bin/jarsigner ] || mancano+=(default-jdk-headless)
if [ ${#mancano[@]} -gt 0 ]; then
    echo "Installo: ${mancano[*]}"
    sudo apt-get update -q
    sudo apt-get install -y --no-install-recommends "${mancano[@]}"
fi
export JAVA_HOME=/usr/lib/jvm/default-java
export PATH="$JAVA_HOME/bin:$PATH"
gh auth status >/dev/null 2>&1 || fermo "accedi prima a GitHub con: gh auth login"
[ "$(gh api user --jq .login)" = "$utente" ] || fermo "gh è collegato a un account diverso da $utente."
echo "Tutto presente."

passo "2. Chiave del catalogo"
if [ ! -e "$chiave" ]; then
    grep -q IMPRONTA_DEL_CATALOGO index.html ||
        fermo "il catalogo esiste già, ma manca la sua chiave in $segreti. Rimettila dalla copia."
    mkdir -p "$segreti"
    chmod 700 "$segreti"
    (umask 077; head -c 32 /dev/urandom | sha256sum | cut -c1-64 > "$segreti/password")
    (umask 077; keytool -genkeypair -keystore "$chiave" -storetype PKCS12 -alias catalogo \
        -keyalg RSA -keysize 4096 -validity 10950 -dname "CN=Catalogo F-Droid di Fabio Carletti" \
        -storepass:file "$segreti/password" 2>/dev/null)
    echo "Creata in $segreti"
else
    echo "Uso quella in $segreti"
fi
impronta=$(keytool -exportcert -keystore "$chiave" -alias catalogo -storepass:file "$segreti/password" 2>/dev/null |
    sha256sum | cut -c1-64 | tr a-f A-F)
sed -i "s/IMPRONTA_DEL_CATALOGO/$impronta/g" index.html README.md
grep -q "$impronta" index.html || fermo "questa non è la chiave del catalogo già pubblicato."

passo "3. Ultima versione di Ascoltario"
lavoro=$(mktemp -d)
trap 'rm -rf "$lavoro"' EXIT
gh release download --repo "$utente/$app" --pattern '*.apk' --pattern '*.sha256' --dir "$lavoro"
apk=$(cd "$lavoro" && ls ./*.apk | head -1 | cut -c3-)
[ -n "$apk" ] || fermo "nell'ultima release non c'è un APK."
[ "$(cut -d' ' -f1 "$lavoro/$apk.sha256")" = "$(sha256sum "$lavoro/$apk" | cut -d' ' -f1)" ] ||
    fermo "$apk non corrisponde alla sua impronta SHA-256."
attesa=$(sed -n 's/^AllowedAPKSigningKeys: *//p' "metadata/$id.yml")
firma=$(apksigner verify --print-certs "$lavoro/$apk" | sed -n 's/.*certificate SHA-256 digest: //p' | head -1)
[ -n "$firma" ] && [ "$firma" = "$attesa" ] || fermo "$apk non è firmato con la chiave di Ascoltario."
/usr/bin/python3 -I - "$lavoro/$apk" "$id" 2> "$lavoro/registro" <<'EOF' || { cat "$lavoro/registro"; fermo "non riesco a leggere la versione di $apk."; }
import re, sys
from fdroidserver import common
nome, codice, versione = common.get_apk_id(sys.argv[1])
if nome != sys.argv[2]:
    sys.exit(f"È un'altra app: {nome}")
scheda = f"metadata/{nome}.yml"
if not re.search(rf"^    versionCode: {codice}$", open(scheda, encoding="utf-8").read(), re.M):
    with open(scheda, "a", encoding="utf-8") as f:
        f.write(f"  - versionName: {versione}\n    versionCode: {codice}\n")
EOF
mkdir -p repo
if [ -e "repo/$apk" ]; then
    cmp -s "repo/$apk" "$lavoro/$apk" || fermo "$apk è diverso da quello già nel catalogo."
    echo "$apk è già nel catalogo."
else
    cp "$lavoro/$apk" repo/
    echo "Aggiunto $apk: impronta e firma corrette."
fi

crea_indice() {
(umask 077; cat > config.yml <<EOF
repo_url: $sito/repo
repo_name: Fabio Carletti aka Ryuw
repo_description: Le app Android di Fabio Carletti, firmate e pubblicate da lui.
repo_icon: icona.png
repo_keyalias: catalogo
keystore: $chiave
keystorepass: {env: CATALOGO_PASSWORD}
keypass: {env: CATALOGO_PASSWORD}
EOF
)
CATALOGO_PASSWORD=$(cat "$segreti/password") fdroid update --pretty > "$lavoro/registro" 2>&1 || {
    cat "$lavoro/registro"
    fermo "fdroid non è riuscito a creare l'indice."
}
python3 -I - "$id" "$impronta" <<'EOF' || fermo "l'indice non è completo."
import hashlib, json, sys
app, impronta = sys.argv[1:]
indice = json.load(open("repo/index-v2.json"))
versioni = sorted(indice["packages"][app]["versions"].values(), key=lambda v: v["manifest"]["versionCode"])
for v in versioni:
    dati = open("repo" + v["file"]["name"], "rb").read()
    if hashlib.sha256(dati).hexdigest() != v["file"]["sha256"]:
        sys.exit("APK e indice non corrispondono: " + v["file"]["name"])
    print("Nel catalogo: Ascoltario", v["manifest"]["versionName"])
if "whatsNew" not in versioni[-1]:
    print("Nota: mancano le novità di questa versione. Si scrivono in "
          f"metadata/{app}/it/changelogs/{versioni[-1]['manifest']['versionCode']}.txt")
EOF
}

passo "4. Indice firmato"
if [ -d .git ] && git rev-parse -q --verify HEAD >/dev/null 2>&1 && [ -z "$(git status --porcelain)" ]; then
    echo "Niente di nuovo: tengo l'indice già firmato."
else
    crea_indice
fi

passo "5. Cosa verrà pubblicato"
[ -d .git ] || git init -q -b main
git add -A
if git diff --cached --name-only | grep -Eq '(^config\.yml$|\.p12$|\.jks$|\.keystore$|password)' ||
    git grep --cached -q -F -f "$segreti/password"; then
    git rm -r -q --cached . >/dev/null
    fermo "tra i file da pubblicare c'è la chiave o la sua password."
fi
if git diff --cached --quiet; then
    echo "Nessuna novità."
else
    git diff --cached --stat=100 | tail -40
    echo
    read -r -p "Pubblico su https://github.com/$utente/fdroid, visibile a tutti? Scrivi si: " risposta
    [ "$risposta" = si ] || fermo "non ho pubblicato nulla."
    git commit -q -m "Catalogo con $apk"
fi

passo "6. Pubblicazione"
gh repo view "$utente/fdroid" >/dev/null 2>&1 ||
    gh repo create "$utente/fdroid" --public --homepage "$sito/" \
        --description "Catalogo F-Droid con le app Android di Fabio Carletti aka Ryuw"
git remote get-url origin >/dev/null 2>&1 || git remote add origin "https://github.com/$utente/fdroid.git"
gh auth setup-git
git push -q -u origin main
gh api "repos/$utente/fdroid/pages" >/dev/null 2>&1 ||
    gh api -X POST "repos/$utente/fdroid/pages" -f 'source[branch]=main' -f 'source[path]=/' >/dev/null
echo "Inviato. GitHub prepara il sito, di solito in un paio di minuti."
online=no
for _ in $(seq 1 40); do
    if curl -fsSL "$sito/repo/entry.jar?$RANDOM" -o "$lavoro/entry.jar" 2>/dev/null &&
        cmp -s "$lavoro/entry.jar" repo/entry.jar; then
        online=si
        break
    fi
    sleep 15
done

echo
if [ "$online" = si ]; then
    echo "CATALOGO ONLINE: $sito/"
else
    echo "Il sito non risponde ancora. Riprova tra poco: $sito/"
fi
echo "Impronta: $impronta"
read -r _ _ indirizzo porta <<< "${SSH_CONNECTION:-- - $(hostname -I | cut -d' ' -f1) 82}"
echo
echo "Se non hai ancora una copia della chiave sul Mac, falla ora. Dal terminale del Mac, non da qui:"
echo "scp -r -P $porta $USER@$indirizzo:.config/catalogo-fdroid ~/Documents/chiave-catalogo-fdroid"
if [ "$online" = si ] && [ -x ./collega-ascoltario.sh ]; then
    ./collega-ascoltario.sh
fi

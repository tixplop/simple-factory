#!/usr/bin/env bash
# Suivi de la commande en cours dans project/factory/suivis/suivi.json. Schéma public, unique, hors plugin :
# schemas/suivi.schema.json du dépôt du plugin, référencé par son URL ($schema).
# À chaque écriture : suivis/suivi.js (le même JSON, pour la page ouverte depuis le disque, où fetch est interdit)
# et la page de statut statut.html à la racine du projet (copie de statut.html du plugin), qui le relit en direct.
# Seul ce script l'écrit, sous verrou, à chaque étape ou changement d'état ; les autres scripts y consignent
# eux-mêmes leurs messages (fonction suivi de lib.sh), seulement si un suivi existe déjà.
# Usage : suivi.sh début <build|improve|release|review|ideate> [arguments…]   nouveau suivi, ou reprise d'un suivi en cours
#         suivi.sh étape <id> <en-cours|fait|ignorée|bloquée|échec> ["<détail>"]
#         suivi.sh avancement <id> <faits> <total> ["<détail>"]
#         suivi.sh tâche <T-nnn> <développement|contrôles|relecture|correction> ["<détail>"]
#         suivi.sh message <info|alerte|erreur> "<texte>"
#         suivi.sh attente "<question posée à l'humain>"
#         suivi.sh activité "<relevé de la surveillance>"
#         suivi.sh fin <terminé|échec|arrêté> ["<résumé>"]
#         suivi.sh                                          résumé en lignes "CLÉ: valeur"
# L'étape boucle suit seule les tâches de plan.md (faites ou bloquées / total) dès qu'elle a commencé.
# Tâches : statut, corrections et relances lus dans plan.md à chaque écriture ; la phase de la tâche en cours
# (tâche) donne sa progression ; fait : 100 %.
# Coûts : chaque écriture note la session Claude Code ($CLAUDE_CODE_SESSION_ID) et extrait, en reprenant où elle
# s'était arrêtée, l'usage de chaque appel API de ses transcriptions et de celles de ses sous-agents
# ($CLAUDE_CONFIG_DIR, sinon ~/.claude : projects/*/<session>.jsonl et <session>/subagents/*.jsonl) dans
# suivis/.usage.tsv. Un appel compte pour la commande, l'étape en cours à son heure (la plus récemment ouverte,
# si une étape s'ouvre pendant une autre : il ne compte jamais deux fois) et la tâche en cours ; son prix
# vient de prix.tsv (tarifs publics de l'API : une estimation, rien n'est facturé à l'appel avec un abonnement).
# Heure : $SUIVI_MAINTENANT (tests), sinon maintenant. Source des messages : $SUIVI_SOURCE, sinon orchestrateur. Codes : 0 ok · 2 erreur d'usage.
D=$(cd "$(dirname "$0")" && pwd)
export SUIVI_INTERNE=1 # pas de boucle : erreur() de lib.sh n'appelle pas suivi.sh depuis suivi.sh
. "$D/lib.sh"
G=$F/suivis
J=$G/suivi.json
PAGE=statut.html
SCHEMA=https://raw.githubusercontent.com/tixplop/simple-factory/master/schemas/suivi.schema.json
U=$G/.usage.tsv          # date, id du message, modèle, vitesse, entrée, cache 5 min, cache 1 h, lecture cache, sortie
OFF=$G/.usage-offsets    # transcription, octets déjà lus
SES=$G/.sessions         # sessions Claude Code de la commande
CC=${CLAUDE_CONFIG_DIR:-$HOME/.claude}

# Étapes de chaque commande : id|poids|titre (le poids pèse dans la progression globale).
etapes_de() {
  case "$1" in
    build) printf '%s\n' 'specifier|15|Spécifier et proposer la stack' 'stack|5|Validation de la stack' 'design|10|Design UX/UI' \
      'plan|10|Plan des tâches' 'boucle|45|Réalisation des tâches' 'suite|10|Suite complète' 'livraison|5|Livraison v0.1.0' ;;
    improve) printf '%s\n' 'verifications|5|Pré-vérifications' 'specifier|15|Spécifier et planifier' 'design|10|Approbation du design' \
      'boucle|55|Réalisation des tâches' 'validation|15|Version et suite complète' ;;
    release) printf '%s\n' 'controles|20|Contrôles avant livraison' 'suite|40|Suite complète' 'livraison|40|Tag et push' ;;
    review) printf '%s\n' 'perimetre|10|Périmètre et version' 'revue|80|Revue du projet' 'rapport|10|Rapport' ;;
    ideate) printf '%s\n' 'probleme|15|Problème et survie' 'perimetre|15|Périmètre' 'comportements|25|Comportements' \
      'contraintes|10|Contraintes' 'interface|20|Interface' 'relecture|10|Relecture' 'cloture|5|Clôture' ;;
    *) return 1 ;;
  esac
}

champ() { sed -n "s/^  \"$1\": \"\(.*\)\",\$/\1/p" "$J" 2>/dev/null | head -1; }

# Verrou : flock sur project/factory/suivis/.lock (libéré à la sortie, même sur erreur) ; sans flock (macOS),
# un dossier verrou, repris s'il est abandonné depuis 5 s.
verrou() {
  if command -v flock >/dev/null; then exec 9>"$G/.lock"; flock -w 10 9; return 0; fi
  V=$G/.lock.d n=0
  until mkdir "$V" 2>/dev/null; do
    n=$((n + 1)); [ $n -lt 50 ] || { rmdir "$V" 2>/dev/null; n=0; }
    sleep 0.1
  done
  trap 'rmdir "$V" 2>/dev/null' EXIT
}

# Le programme awk lit le suivi actuel (disposition fixe : une étape, un message par ligne), applique OP et
# réécrit tout. Les textes reçus par l'environnement sont échappés une fois ; ceux lus restent échappés.
AWK='
function esc(s,   j, c, o) { # sans gsub pour \ et " : leur remplacement diffère entre awk
  gsub(/[\001-\037]/, " ", s); o = ""
  for (j = 1; j <= length(s); j++) { c = substr(s, j, 1); o = o (c == "\\" ? "\\\\" : c == "\"" ? "\\\"" : c) }
  return o
}
function get(s, k,   i, r, j, c, o) {
  i = index(s, "\"" k "\": "); if (!i) return ""
  r = substr(s, i + length(k) + 4)
  if (substr(r, 1, 1) == "\"") {
    o = ""
    for (j = 2; j <= length(r); j++) { c = substr(r, j, 1); if (c == "\\") { o = o c substr(r, j + 1, 1); j++; continue }; if (c == "\"") break; o = o c }
    return o
  }
  match(r, /^[^,}]*/); o = substr(r, 1, RLENGTH); return o == "null" ? "" : o
}
function unesc(v,   j, c, o) { o = ""; for (j = 1; j <= length(v); j++) { c = substr(v, j, 1); if (c == "\\") { j++; c = substr(v, j, 1) }; o = o c }; return o }
function s(v) { return "\"" v "\"" }
function n(v) { return v == "" ? "null" : "\"" v "\"" }
function z(v) { return v == "" ? "null" : v }
function msg(niv, t) { nm++; M[nm] = "{\"date\": " s(NOW) ", \"niveau\": " s(niv) ", \"etape\": " n(H["etape_courante"]) ", \"source\": " s(esc(SRC)) ", \"texte\": " s(t) "}" }
function trouver(id,   i) { for (i = 1; i <= ne; i++) if (E[i, "id"] == id) return i; print "ERREUR: étape inconnue : " id " (étapes : " ids() ")" > "/dev/stderr"; exit 3 }
function ids(   i, o) { o = ""; for (i = 1; i <= ne; i++) o = o (i > 1 ? ", " : "") E[i, "id"]; return o }
# Coûts : prix de chaque enregistrement (tarifs de prix.tsv), puis cumul par fenêtre [debut, fin).
function tarifs(   nl, L, i, f) {
  nl = split(ENVIRON["PRIX"], L, "\n")
  for (i = 1; i <= nl; i++) {
    if (L[i] ~ /^Relevé: /) { RELEVE = substr(L[i], 9); continue }
    if (L[i] ~ /^#/ || L[i] == "") continue
    split(L[i], f, "\t"); P[f[1]] = L[i]
  }
}
function prix(r,   f, p, k, x) {
  split(r, f, "\t"); if (!(f[3] in P)) return -1
  split(P[f[3]], p, "\t")
  k = (f[4] == "fast" ? p[7] : 1) * (p[8] > 0 && f[5] + f[6] + f[7] + f[8] > p[8] ? p[9] : 1)
  x = f[5] * p[2] + f[6] * p[3] + f[7] * p[4] + f[8] * p[5] + f[9] * p[6]
  return x * k / 1000000
}
function cumuler(cle, a, b,   r) { # a <= date < b (b vide : en cours)
  if (a == "") return
  for (r in RU) if (RD[r] >= a && (b == "" || RD[r] < b)) {
    CO[cle, "appels"]++; CO[cle, "entree"] += RF[r, 5]; CO[cle, "cache_ecriture"] += RF[r, 6] + RF[r, 7]
    CO[cle, "cache_lecture"] += RF[r, 8]; CO[cle, "sortie"] += RF[r, 9]
    if (RP[r] < 0) CO[cle, "sans_tarif"]++; else CO[cle, "usd"] += RP[r]
  }
}
# Étapes : un appel compte pour une seule étape, la plus récemment ouverte de celles en cours à son heure
# (design ouvert pendant specifier : ses appels ne comptent que pour design). La somme des étapes = la commande.
function cumuler_etapes(fc,   r, i, b, o, ob) {
  for (r in RU) {
    o = 0; ob = ""
    for (i = 1; i <= ne; i++) {
      if (E[i, "statut"] == "ignorée" || E[i, "debut"] == "") continue
      b = E[i, "fin"] != "" ? E[i, "fin"] : fc
      if (RD[r] >= E[i, "debut"] && (b == "" || RD[r] < b) && E[i, "debut"] >= ob) { o = i; ob = E[i, "debut"] }
    }
    if (!o) continue
    CO["e" o, "appels"]++; CO["e" o, "entree"] += RF[r, 5]; CO["e" o, "cache_ecriture"] += RF[r, 6] + RF[r, 7]
    CO["e" o, "cache_lecture"] += RF[r, 8]; CO["e" o, "sortie"] += RF[r, 9]
    if (RP[r] < 0) CO["e" o, "sans_tarif"]++; else CO["e" o, "usd"] += RP[r]
  }
}
function cout(cle) {
  return "{\"appels\": " CO[cle, "appels"] + 0 ", \"entree\": " CO[cle, "entree"] + 0 ", \"cache_ecriture\": " CO[cle, "cache_ecriture"] + 0 \
    ", \"cache_lecture\": " CO[cle, "cache_lecture"] + 0 ", \"sortie\": " CO[cle, "sortie"] + 0 ", \"usd\": " sprintf("%.4f", CO[cle, "usd"]) \
    ", \"sans_tarif\": " CO[cle, "sans_tarif"] + 0 "}"
}
function reprendre() { if (H["statut"] != "en-cours") { H["statut"] = "en-cours"; H["fin"] = "" } }
BEGIN { UF = ENVIRON["UF"]; H0 = ENVIRON["H0"]; NOW = ENVIRON["NOW"]; SRC = ENVIRON["SRC"]; OP = ENVIRON["OP"]; A1 = ENVIRON["A1"]; A2 = ENVIRON["A2"]; A3 = ENVIRON["A3"]; A4 = ENVIRON["A4"]
  split("id titre poids statut progression faits total detail debut fin", K, " ")
  split("id titre statut phase progression corrections relances detail debut fin", KT, " ")
  PH["développement"] = 25; PH["correction"] = 40; PH["contrôles"] = 60; PH["relecture"] = 80 }
FILENAME == UF { if ($1 >= H0 || H0 == "") RU[$2 != "" ? $2 : "l" NR] = $0; next }
/^  "etapes": \[/ { sec = "e"; next }
/^  "messages": \[/ { sec = "m"; next }
/^  "taches": \[/ { sec = "t"; next }
sec == "t" && /^    \{/ { nt++; for (i = 1; i in KT; i++) TA[nt, KT[i]] = get($0, KT[i]); TI[TA[nt, "id"]] = nt; next }
/^  \]/ { sec = ""; next }
sec == "e" && /^    \{/ { ne++; for (i = 1; i in K; i++) E[ne, K[i]] = get($0, K[i]); next }
sec == "m" && /^    \{/ { nm++; l = $0; sub(/,$/, "", l); sub(/^ +/, "", l); M[nm] = l; next }
sec == "" && /^  "activite": \{/ { H["act_date"] = get($0, "date"); H["act_texte"] = get($0, "texte"); next }
sec == "" && /^  "[a-z_]+": / { k = substr($0, 4); k = substr(k, 1, index(k, "\"") - 1); H[k] = get($0, k) }
END {
  if (OP == "init") {
    H["commande"] = A1; H["arguments"] = esc(A2); H["statut"] = "en-cours"; H["debut"] = NOW; H["fin"] = ""; H["etape_courante"] = ""
    nc = split(ENVIRON["CATALOGUE"], C, "\n")
    for (i = 1; i <= nc; i++) { if (C[i] == "") continue; split(C[i], c, "|"); ne++
      E[ne, "id"] = c[1]; E[ne, "poids"] = c[2]; E[ne, "titre"] = esc(c[3]); E[ne, "statut"] = "à-faire" }
    msg("info", esc("Début de " A1 (A2 != "" ? " " A2 : "")))
  } else if (OP == "reprise") {
    reprendre(); msg("info", esc("Reprise de " H["commande"] (A2 != "" ? " : " A2 : "")))
  } else if (OP == "etape") {
    i = trouver(A1); reprendre(); E[i, "statut"] = A2; if (A3 != "") E[i, "detail"] = esc(A3)
    if (E[i, "debut"] == "") E[i, "debut"] = NOW
    if (A2 == "en-cours") { E[i, "fin"] = ""; H["etape_courante"] = A1 } else if (A2 != "ignorée") E[i, "fin"] = NOW
    if (A2 == "ignorée" && E[i, "fin"] == "") E[i, "debut"] = ""
    if (A2 == "bloquée") msg("alerte", E[i, "titre"] " : bloquée" (A3 != "" ? " : " esc(A3) : ""))
    if (A2 == "échec") msg("erreur", E[i, "titre"] " : échec" (A3 != "" ? " : " esc(A3) : ""))
  } else if (OP == "avancement") {
    i = trouver(A1); reprendre(); E[i, "faits"] = A2; E[i, "total"] = A3; if (A4 != "") E[i, "detail"] = esc(A4)
    if (E[i, "statut"] == "à-faire") { E[i, "statut"] = "en-cours"; E[i, "debut"] = NOW; H["etape_courante"] = A1 }
  } else if (OP == "message") {
    msg(A1, esc(A2))
  } else if (OP == "attente") {
    H["statut"] = "en-attente"; msg("info", esc("En attente de ta réponse : " A1))
  } else if (OP == "activite") {
    H["act_date"] = NOW; H["act_texte"] = esc(A1)
  } else if (OP == "fin") {
    for (i = 1; i <= ne; i++) {
      if (A1 == "terminé" && E[i, "statut"] == "à-faire") E[i, "statut"] = "ignorée"
      if (E[i, "statut"] == "en-cours" && A1 != "arrêté") { E[i, "statut"] = A1 == "terminé" ? "fait" : "échec"; E[i, "fin"] = NOW }
    }
    H["statut"] = A1; H["fin"] = NOW
    msg(A1 == "terminé" ? "info" : A1 == "échec" ? "erreur" : "alerte", esc("Fin de " H["commande"] " : " A1 (A2 != "" ? " : " A2 : "")))
  }
  if (OP == "tache") reprendre()
  # Tâches de plan.md, avec la phase, le détail et les dates gardés du suivi
  ntl = split(ENVIRON["TACHES"], L, "\n"); n2 = 0; vu = 0
  for (i = 1; i <= ntl; i++) {
    if (L[i] == "") continue; split(L[i], TF, "\t"); n2++; o = (TF[1] in TI) ? TI[TF[1]] : 0
    N[n2, "id"] = TF[1]; N[n2, "titre"] = esc(TF[3]); N[n2, "corrections"] = TF[4] + 0; N[n2, "relances"] = TF[5] + 0
    split("phase detail debut fin progression", G, " "); for (j = 1; j in G; j++) N[n2, G[j]] = o ? TA[o, G[j]] : ""
    if (OP == "tache" && TF[1] == A1) { vu = 1; N[n2, "phase"] = A2; N[n2, "detail"] = esc(A3); N[n2, "fin"] = ""; if (N[n2, "debut"] == "") N[n2, "debut"] = NOW }
    st = TF[2]
    if (st == "fait" || st == "bloquée") { if (N[n2, "fin"] == "" && N[n2, "debut"] != "") N[n2, "fin"] = NOW; if (st == "fait") { N[n2, "phase"] = ""; N[n2, "progression"] = 100 } }
    else { st = N[n2, "phase"] != "" ? "en-cours" : "à-faire"; N[n2, "progression"] = st == "en-cours" ? PH[N[n2, "phase"]] : 0 }
    N[n2, "statut"] = st; if (N[n2, "progression"] == "") N[n2, "progression"] = 0
  }
  if (OP == "tache" && !vu) { print "ERREUR: tâche " A1 " absente de plan.md" > "/dev/stderr"; exit 3 }
  if (ENVIRON["PRODUIT"] != "") H["produit"] = ENVIRON["PRODUIT"]

  # Boucle : avancement des tâches de plan.md, dès qu elle a commencé
  pt = ENVIRON["PT"] + 0
  for (i = 1; i <= ne; i++) if (E[i, "id"] == "boucle" && E[i, "statut"] != "à-faire" && E[i, "statut"] != "ignorée" && pt > 0) {
    E[i, "faits"] = ENVIRON["PF"] + ENVIRON["PB"]; E[i, "total"] = pt }

  # Progression par étape, puis globale (pondérée, étapes ignorées exclues)
  sp = 0; sw = 0
  for (i = 1; i <= ne; i++) {
    t = E[i, "total"] + 0; f = E[i, "faits"] + 0
    if (t > 0) { p = int(f * 100 / t); if (p > 100) p = 100 } else p = E[i, "statut"] == "fait" ? 100 : 0
    E[i, "progression"] = p
    if (E[i, "statut"] != "ignorée") { sp += p * E[i, "poids"]; sw += E[i, "poids"] }
  }
  H["progression"] = sw ? int(sp / sw) : 0
  if (H["statut"] == "terminé") H["progression"] = 100
  ci = ca = ce = 0; d = nm > 1000 ? nm - 999 : 1
  for (j = d; j <= nm; j++) { v = get(M[j], "niveau"); if (v == "info") ci++; else if (v == "alerte") ca++; else if (v == "erreur") ce++ }

  # Coûts de la commande, de chaque étape et de chaque tâche
  tarifs(); fc = H["fin"]
  for (r in RU) { RD[r] = substr(RU[r], 1, index(RU[r], "\t") - 1); split(RU[r], f9, "\t"); for (j = 5; j <= 9; j++) RF[r, j] = f9[j] + 0; RP[r] = prix(RU[r]) }
  cumuler("cmd", H["debut"], fc)
  cumuler_etapes(fc)
  for (i = 1; i <= n2; i++) cumuler("t" i, N[i, "debut"], N[i, "fin"] != "" ? N[i, "fin"] : fc)

  if (OP == "resume") {
    print "SUIVI: " H["commande"] " · " H["statut"] " · " H["progression"] " % · étape : " (H["etape_courante"] != "" ? H["etape_courante"] : "aucune") " · mis à jour " H["mise_a_jour"]
    for (i = 1; i <= ne; i++) print "ÉTAPE: " E[i, "id"] " " E[i, "statut"] " " E[i, "progression"] " %" (E[i, "total"] != "" ? " (" E[i, "faits"] "/" E[i, "total"] ")" : "") (E[i, "detail"] != "" ? " · " unesc(E[i, "detail"]) : "")
    for (i = 1; i <= n2; i++) { CT[N[i, "statut"]]++; if (N[i, "statut"] == "en-cours") print "TÂCHE: " N[i, "id"] " " N[i, "phase"] " " N[i, "progression"] " %" (N[i, "corrections"] ? " · corrections " N[i, "corrections"] : "") (N[i, "detail"] != "" ? " · " unesc(N[i, "detail"]) : "") }
    if (n2) print "TÂCHES: " CT["fait"] + 0 " faites · " CT["en-cours"] + 0 " en cours · " CT["bloquée"] + 0 " bloquées · " CT["à-faire"] + 0 " à faire"
    tk = CO["cmd", "entree"] + CO["cmd", "cache_ecriture"] + CO["cmd", "cache_lecture"] + CO["cmd", "sortie"]
    print "COÛT: " sprintf("%.2f", CO["cmd", "usd"]) " $ estimés · " tk " tokens · " CO["cmd", "appels"] + 0 " appels" (CO["cmd", "sans_tarif"] ? " · " CO["cmd", "sans_tarif"] " sans tarif" : "")
    print "MESSAGES: " ci " info · " ca " alertes · " ce " erreurs"
    for (j = d; j <= nm; j++) { v = get(M[j], "niveau"); if (v != "info") last[++nl] = toupper(v) ": " get(M[j], "date") " " unesc(get(M[j], "texte")) }
    for (j = (nl > 5 ? nl - 4 : 1); j <= nl; j++) print last[j]
    exit
  }

  print "{"
  print "  \"$schema\": \"" ENVIRON["SCHEMA"] "\","
  print "  \"format\": 1,"
  print "  \"commande\": " s(H["commande"]) ","
  print "  \"arguments\": " s(H["arguments"]) ","
  print "  \"produit\": " s(H["produit"]) ","
  print "  \"statut\": " s(H["statut"]) ","
  print "  \"debut\": " s(H["debut"]) ","
  print "  \"mise_a_jour\": " s(NOW) ","
  print "  \"fin\": " n(H["fin"]) ","
  print "  \"progression\": " H["progression"] ","
  print "  \"etape_courante\": " n(H["etape_courante"]) ","
  print "  \"activite\": " (H["act_date"] == "" ? "null" : "{\"date\": " s(H["act_date"]) ", \"texte\": " s(H["act_texte"]) "}") ","
  print "  \"compteurs\": {\"info\": " ci ", \"alerte\": " ca ", \"erreur\": " ce "},"
  print "  \"cout\": " cout("cmd") ","
  print "  \"tarifs\": " s(RELEVE) ","
  print "  \"etapes\": ["
  for (i = 1; i <= ne; i++)
    print "    {\"id\": " s(E[i, "id"]) ", \"titre\": " s(E[i, "titre"]) ", \"poids\": " E[i, "poids"] ", \"statut\": " s(E[i, "statut"]) \
      ", \"progression\": " E[i, "progression"] ", \"faits\": " z(E[i, "faits"]) ", \"total\": " z(E[i, "total"]) \
      ", \"detail\": " s(E[i, "detail"]) ", \"debut\": " n(E[i, "debut"]) ", \"fin\": " n(E[i, "fin"]) ", \"cout\": " cout("e" i) "}" (i < ne ? "," : "")
  print "  ],"
  print "  \"taches\": ["
  for (i = 1; i <= n2; i++)
    print "    {\"id\": " s(N[i, "id"]) ", \"titre\": " s(N[i, "titre"]) ", \"statut\": " s(N[i, "statut"]) ", \"phase\": " n(N[i, "phase"]) \
      ", \"progression\": " N[i, "progression"] ", \"corrections\": " N[i, "corrections"] ", \"relances\": " N[i, "relances"] \
      ", \"detail\": " s(N[i, "detail"]) ", \"debut\": " n(N[i, "debut"]) ", \"fin\": " n(N[i, "fin"]) ", \"cout\": " cout("t" i) "}" (i < n2 ? "," : "")
  print "  ],"
  print "  \"messages\": ["
  for (j = d; j <= nm; j++) print "    " M[j] (j < nm ? "," : "")
  print "  ]"
  print "}"
}'

# Applique OP au suivi (réécriture atomique) ; résumé : affiche sans écrire.
appliquer() {
  t=$(taches)
  export OP NOW=${SUIVI_MAINTENANT:-$(date -u +%Y-%m-%dT%H:%M:%SZ)} SRC=${SUIVI_SOURCE:-orchestrateur} PRODUIT=$(produit) \
    PT=$(printf '%s\n' "$t" | grep -c .) PF=$(printf '%s\n' "$t" | awk -F'\t' '$2 == "fait"' | grep -c .) \
    PB=$(printf '%s\n' "$t" | awk -F'\t' '$2 == "bloquée"' | grep -c .) A1=${A1:-} A2=${A2:-} A3=${A3:-} A4=${A4:-} CATALOGUE=${CATALOGUE:-} SCHEMA TACHES="$(taches_plan)"
  src=$J; [ "$OP" = init ] && src=/dev/null
  mkdir -p "$G"; touch "$U"
  if [ "$OP" != resume ]; then
    [ "$OP" = init ] && : >"$SES" # nouvelle commande : ses seules sessions ; l'usage antérieur est ignoré (H0)
    sid=${CLAUDE_CODE_SESSION_ID:-}
    [ -n "$sid" ] && ! grep -qxF "$sid" "$SES" 2>/dev/null && echo "$sid" >>"$SES"
    extraire_usage
  fi
  export UF=$U PRIX="$(cat "$D/prix.tsv" 2>/dev/null)" H0=$([ "$OP" = init ] && echo "$NOW")
  if [ "$OP" = resume ]; then LC_NUMERIC=C awk "$AWK" "$U" "$src"; return; fi
  LC_NUMERIC=C awk "$AWK" "$U" "$src" >"$J.tmp" || { rm -f "$J.tmp"; exit 2; }
  [ "$OP" = init ] && { awk -F'\t' -v h="$NOW" '$1 >= h' "$U" >"$U.tmp"; mv "$U.tmp" "$U"; }
  mv "$J.tmp" "$J"
  { printf 'suiviRecu('; cat "$J"; printf ');\n'; } >"$G/suivi.js.tmp" && mv "$G/suivi.js.tmp" "$G/suivi.js"
  cmp -s "$D/statut.html" "$PAGE" || cp "$D/statut.html" "$PAGE"
}

# Extrait des transcriptions des sessions de la commande l'usage des appels API qu'elles ont ajoutés depuis la
# dernière lecture (lignes complètes seulement), une ligne par message dans $U (doublons : le dernier compte).
EXTRAIRE='
function num(s, k,   i, r) { i = index(s, k); if (!i) return 0; r = substr(s, i + length(k)); match(r, /^[0-9]+/); return RLENGTH > 0 ? substr(r, 1, RLENGTH) + 0 : 0 }
function txt(s, k,   i, r) { i = index(s, k); if (!i) return ""; r = substr(s, i + length(k)); return substr(r, 1, index(r, "\"") - 1) }
{ u = index($0, "\"usage\":{\"input_tokens\":"); m = index($0, "\"message\":{"); if (!u || !m || m > u) next
  ms = substr($0, m, u - m); us = substr($0, u)
  r = $0; ts = ""; while ((i = index(r, "\"timestamp\":\"")) > 0) { r = substr(r, i + 13); ts = substr(r, 1, index(r, "\"") - 1) }
  if (ts == "") next
  c1 = num(us, "\"ephemeral_1h_input_tokens\":"); cw = num(us, "\"cache_creation_input_tokens\":")
  print substr(ts, 1, 19) "Z\t" txt(ms, "\"id\":\"") "\t" txt(ms, "\"model\":\"") "\t" (txt(us, "\"speed\":\"") == "fast" ? "fast" : "standard") "\t" \
    num(us, "\"input_tokens\":") "\t" (cw - c1 > 0 ? cw - c1 : 0) "\t" c1 "\t" num(us, "\"cache_read_input_tokens\":") "\t" num(us, "\"output_tokens\":") }'
extraire_usage() {
  [ -s "$SES" ] || return 0
  touch "$OFF"; : >"$OFF.tmp"
  while read -r sid; do
    for m in "$CC"/projects/*/"$sid".jsonl; do
      [ -f "$m" ] || continue
      for f in "$m" "${m%.jsonl}"/subagents/*.jsonl; do
        [ -f "$f" ] || continue
        taille=$(($(wc -c <"$f"))); off=$(awk -F'\t' -v f="$f" '$1 == f { o = $2 } END { print o + 0 }' "$OFF")
        [ "$taille" -lt "$off" ] && off=0 # transcription réécrite : tout relire
        if [ "$taille" -gt "$off" ]; then
          tail -c +$((off + 1)) "$f" | head -c $((taille - off)) >"$G/.morceau"; k=$((taille - off))
          [ "$(tail -c 1 "$G/.morceau" | od -An -tx1 | tr -d ' \n')" = 0a ] || k=$((k - $(tail -n 1 "$G/.morceau" | wc -c)))
          [ $k -gt 0 ] && { head -c $k "$G/.morceau" | LC_ALL=C awk "$EXTRAIRE" >>"$U"; off=$((off + k)); }
        fi
        printf '%s\t%s\n' "$f" "$off" >>"$OFF.tmp"
      done
    done
  done <"$SES"
  mv "$OFF.tmp" "$OFF"; rm -f "$G/.morceau"
}

# Tâches de plan.md : id, statut, titre, corrections, relances (séparés par des tabulations).
taches_plan() {
  awk 'function sortir() { if (id) print id "\t" st "\t" ti "\t" c "\t" r }
       /^### T-[0-9]+ / { sortir(); id = $2; ti = $0; sub(/^### T-[0-9]+ *[—-]* */, "", ti); st = "à-faire"; c = r = 0; next }
       /^##/ { sortir(); id = "" }
       id && /^Statut: / { st = $2 } id && /^Corrections: / { c = $2 } id && /^Relances: / { r = $2 }
       END { sortir() }' "$PLAN" 2>/dev/null
}

statut_dans() { v=$1; shift; for x in "$@"; do [ "$v" = "$x" ] && return 0; done; return 1; }
exiger_suivi() { [ -f "$J" ] || erreur "pas de suivi en cours ($J) : lance d'abord suivi.sh début <commande>"; }
entier() { case "$1" in '' | *[!0-9]*) erreur "nombre attendu : $1" ;; esac; }

case "${1:-}" in
  "") exiger_suivi; OP=resume appliquer; exit ;;
  début | debut)
    c=${2:-}; CATALOGUE=$(etapes_de "$c") || erreur "commande inconnue : ${c:-rien} (build, improve, release, review, ideate)"
    shift 2; A1=$c A2="$*"
    mkdir -p "$G"; verrou
    if [ "$(champ commande)" = "$c" ] && statut_dans "$(champ statut)" en-cours en-attente; then OP=reprise
    else [ -f "$J" ] && mv "$J" "$G/suivi-precedent.json"; OP=init; fi
    appliquer ;;
  étape | etape)
    exiger_suivi; A1=${2:-} A2=${3:-} A3=${4:-}
    [ -n "$A1" ] || erreur "usage : suivi.sh étape <id> <statut> [\"<détail>\"]"
    statut_dans "$A2" en-cours fait ignorée bloquée échec || erreur "statut d'étape inconnu : ${A2:-rien} (en-cours, fait, ignorée, bloquée, échec)"
    verrou; OP=etape appliquer ;;
  avancement)
    exiger_suivi; A1=${2:-} A2=${3:-} A3=${4:-} A4=${5:-}; entier "$A2"; entier "$A3"
    verrou; OP=avancement appliquer ;;
  tâche | tache)
    exiger_suivi; A1=${2:-} A2=${3:-} A3=${4:-}
    case "$A1" in T-[0-9]*) ;; *) erreur "usage : suivi.sh tâche T-nnn <phase> [\"<détail>\"]" ;; esac
    statut_dans "$A2" développement contrôles relecture correction || erreur "phase inconnue : ${A2:-rien} (développement, contrôles, relecture, correction)"
    verrou; OP=tache appliquer ;;
  message)
    exiger_suivi; A1=${2:-} A2=${3:-}
    statut_dans "$A1" info alerte erreur || erreur "niveau inconnu : ${A1:-rien} (info, alerte, erreur)"
    [ -n "$A2" ] || erreur "texte du message manquant"
    verrou; OP=message appliquer ;;
  attente) exiger_suivi; A1=${2:-}; [ -n "$A1" ] || erreur "question manquante"; verrou; OP=attente appliquer ;;
  activité | activite) exiger_suivi; A1=${2:-}; verrou; OP=activite appliquer ;;
  fin)
    exiger_suivi; A1=${2:-} A2=${3:-}
    statut_dans "$A1" terminé échec arrêté || erreur "statut de fin inconnu : ${A1:-rien} (terminé, échec, arrêté)"
    verrou; OP=fin appliquer ;;
  *) erreur "action inconnue : $1 (début, étape, tâche, avancement, message, attente, activité, fin)" ;;
esac
r=$?
[ $r = 0 ] && [ -f "$J" ] && echo "SUIVI: $(champ statut) · $(sed -n 's/^  "progression": \([0-9]*\),$/\1/p' "$J") %"
[ $r = 0 ] && [ -n "${c:-}" ] && echo "PAGE: $PWD/$PAGE"
exit $r

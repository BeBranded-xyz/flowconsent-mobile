#!/usr/bin/env bash
# Vérifie que toutes les copies vendorisées des fixtures du contrat v1 sont
# identiques entre elles, et identiques à la source de vérité (le paquet npm
# @flowconsent/server-sdk) quand celui-ci est publié.
#
# La règle du repo : une fixture vendorisée ne s'édite JAMAIS ici. Toute
# divergence se corrige en re-copiant depuis la source amont
# (flowapps/packages/flowconsent-server-sdk/contract-fixtures/v1.json,
# publiée avec le paquet npm) — jamais en modifiant une copie locale.
set -euo pipefail

cd "$(dirname "$0")/.."

# Toutes les copies vendorisées du repo. En ajouter une ici si un nouveau
# runtime vendorise les fixtures.
COPIES=(
  "core/src/test/resources/contract-fixtures/v1.json"
  "Tests/FlowConsentCoreTests/Resources/v1.json"
)

status=0
reference="${COPIES[0]}"

for copy in "${COPIES[@]}"; do
  if [ ! -f "$copy" ]; then
    echo "::error::Copie vendorisée introuvable : $copy (mettre à jour COPIES dans scripts/check-fixtures-sync.sh si le fichier a été déplacé)."
    status=1
  fi
done
[ "$status" -ne 0 ] && exit "$status"

for copy in "${COPIES[@]:1}"; do
  if ! diff -q "$reference" "$copy" >/dev/null; then
    echo "::error::Fixtures désynchronisées : $copy diffère de $reference. Les copies vendorisées doivent être identiques octet pour octet — re-copier TOUTES les copies depuis la source de vérité (@flowconsent/server-sdk, amont : flowapps/packages/flowconsent-server-sdk/contract-fixtures/v1.json), ne jamais éditer une fixture localement."
    status=1
  fi
done

# Comparaison à la source de vérité npm. Tant que @flowconsent/server-sdk
# n'est pas publié sur npm (E404), cette étape est neutralisée : seules les
# copies internes sont comparées entre elles (limite documentée dans
# RELEASING.md). Dès la publication du paquet, la comparaison devient active
# sans rien changer ici.
tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

if pack_output=$(cd "$tmpdir" && npm pack "@flowconsent/server-sdk" 2>&1); then
  tarball="$tmpdir/$(printf '%s\n' "$pack_output" | tail -n 1)"
  tar -xzf "$tarball" -C "$tmpdir"
  upstream="$tmpdir/package/contract-fixtures/v1.json"
  if [ ! -f "$upstream" ]; then
    echo "::error::Le paquet npm @flowconsent/server-sdk ne contient pas contract-fixtures/v1.json — vérifier le champ files de son package.json."
    status=1
  elif ! diff -q "$upstream" "$reference" >/dev/null; then
    echo "::error::Fixtures désynchronisées avec la source de vérité npm : $reference diffère du contract-fixtures/v1.json publié par @flowconsent/server-sdk. Re-copier le fichier npm vers toutes les copies vendorisées du repo (${COPIES[*]})."
    status=1
  else
    echo "Fixtures alignées avec @flowconsent/server-sdk (npm)."
  fi
elif printf '%s\n' "$pack_output" | grep -q "E404"; then
  echo "::notice::@flowconsent/server-sdk n'est pas (encore) publié sur npm : comparaison amont ignorée, seules les copies internes ont été comparées entre elles."
else
  echo "::error::npm pack @flowconsent/server-sdk a échoué pour une autre raison qu'un paquet non publié :"
  printf '%s\n' "$pack_output"
  status=1
fi

if [ "$status" -eq 0 ]; then
  echo "Toutes les copies vendorisées des fixtures sont identiques (${#COPIES[@]} copies)."
fi
exit "$status"

#!/usr/bin/env bash
# Run from the repository root after npm run build.
set -euo pipefail

node <<'JS'
const pkg = require('./package.json');
if (Object.keys(pkg.dependencies || {}).length || Object.keys(pkg.optionalDependencies || {}).length) {
  throw new Error('The package must have no runtime dependencies');
}
if (!pkg.n8n.nodes.length) throw new Error('Missing node declaration');
JS

mkdir -p out
if [[ -n $(ls -A out) ]]; then echo "Use an empty out/ directory" >&2; exit 1; fi
npm pack --ignore-scripts --pack-destination out --silent
tar -tzf out/*.tgz > out/files.txt
node <<'JS'
const files = require('node:fs').readFileSync('out/files.txt', 'utf8').trim().split('\n');
for (const name of [...require('./package.json').n8n.nodes, 'LICENSE.md', 'NOTICE']) {
  if (!files.includes('package/' + name)) throw new Error('Missing ' + name);
}
for (const file of files) {
  if (!/^package\/(?:dist\/nodes\/FormatTemplate\/|LICENSES\/|(?:LICENSE\.md|NOTICE|package\.json|README(?:\.fr)?\.md)$)/.test(file)
      || /(?:\.map$|\/v5\/|__tests__\/|\.tsbuildinfo$)/.test(file)) throw new Error('Unexpected file ' + file);
}
JS
rm out/files.txt
python3 -m zipfile -c out/examples.zip examples/*.json
cp CHANGELOG.md out/
(
  cd out
  sha256sum ./*.tgz examples.zip CHANGELOG.md > SHA256SUMS
  sha256sum -c SHA256SUMS
)

# Import the very files shipped in the zip. Exercise the offline example and a v5 copy.
samples=$(mktemp -d)
trap 'rm -rf "$samples"' EXIT
python3 -m zipfile -e out/examples.zip "$samples"
chmod 755 "$samples" out
chmod 644 "$samples"/*.json out/*.tgz
docker run --rm --label jetable=oui --network none \
  -v "$PWD/out:/package:ro" -v "$samples:/samples:ro" \
  -e N8N_DIAGNOSTICS_ENABLED=false -e N8N_VERSION_NOTIFICATIONS_ENABLED=false \
  --entrypoint sh docker.n8n.io/n8nio/n8n:2.50.9 -ec '
    mkdir -p "$HOME/.n8n/nodes"
    cd "$HOME/.n8n/nodes"
    echo "{\"name\":\"installed-nodes\",\"private\":true}" > package.json
    npm install --offline --legacy-peer-deps --ignore-scripts --no-audit --no-fund /package/*.tgz
    cd /tmp
    n8n import:workflow --input=/samples/offline.json > import.log || { cat import.log; exit 1; }
    id=$(n8n list:workflow --onlyId)
    n8n execute --id "$id" --rawOutput > result || { tail -20 result; exit 1; }
    node -e "
      const text = require(\"fs\").readFileSync(\"result\", \"utf8\");
      const data = JSON.parse(text.slice(text.indexOf(\"{\"))).data.resultData;
      const rows = data.runData[\"Format Template\"][0].data.main[0];
      const first = rows[0].json.customer;
      if (data.error || rows.length !== 4 || first.name !== \"Jean-Pierre Dupont\" ||
          first.phone !== \"03 20 00 00 00\" || first.country !== \"GB\") process.exit(1);
      console.log(\"Offline workflow passed\", rows.length);
    "
    node -e "
      const old = require(\"/samples/offline.json\");
      old.id = \"ZZFormatLegacy05\";
      old.name = \"ZZ Format Template v5\";
      old.nodes.find(n => n.name === \"Format Template\").typeVersion = 5;
      require(\"fs\").writeFileSync(\"old.json\", JSON.stringify(old));
    "
    n8n import:workflow --input=/tmp/old.json > import.log || { cat import.log; exit 1; }
    if n8n execute --id ZZFormatLegacy05 --rawOutput > old.log 2>&1; then
      echo "A v5 workflow ran without migration" >&2
      exit 1
    fi
    grep -Fq "Format Template requires typeVersion 6" old.log || { tail -20 old.log; exit 1; }
    echo "Old workflow rejected before processing"
    for file in /samples/*.json; do
      if [ "$file" != /samples/offline.json ]; then
        n8n import:workflow --input="$file" > import.log || { cat import.log; exit 1; }
      fi
      echo "Imported $file"
    done
  '

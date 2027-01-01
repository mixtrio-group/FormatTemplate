# Format Template — node communautaire n8n

[![GitHub Releases](https://img.shields.io/badge/download-GitHub%20Releases-1967ce)](https://github.com/mixtrio-group/FormatTemplate/releases)
[![CI](https://github.com/mixtrio-group/FormatTemplate/actions/workflows/ci.yml/badge.svg)](https://github.com/mixtrio-group/FormatTemplate/actions/workflows/ci.yml)
[![Licence : MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE.md)

Uniformisez les noms, téléphones et codes pays dans un seul node n8n. Pour les adresses
françaises, vous pouvez aussi vérifier les données dans la Base Adresse Nationale.

[Télécharger la version 1.0.1](https://github.com/mixtrio-group/FormatTemplate/releases/tag/v1.0.1) · [Installation](#installation-sur-n8n-auto-hébergé) · [Architecture interne](#architecture-interne) · [English](README.md)

> [!WARNING]
> **Rupture de compatibilité dans la 1.0.1.** Seule la `typeVersion: 6` est prise en charge.
> Si un workflow contient un node en v5, conservez votre installation précédente et
> [migrez une copie du workflow](nodes/FormatTemplate/docs/MIGRATION-V5-V6.md) avant la mise à jour.

![Canevas n8n après le traitement de quatre contacts par Format Template](docs/images/contacts.png)

*Dans cet [exemple hors ligne](examples/offline.json), les quatre contacts conservent leur ordre. Chaque contact reçoit un compte rendu par champ.*

| Transformation | Entrée | Sortie |
|---|---|---|
| **Téléphone** | `+33 3 20 00 00 00`, `+44 20 7946 0958` | `03 20 00 00 00`, `020 7946 0958` (national), `+44 20 7946 0958` (international), `+442079460958` (E.164), ou votre propre masque — tous les pays |
| **Casse** | `jean-pierre DUPONT` | `Jean-Pierre Dupont` (titre, majuscules, minuscules, capitale initiale) |
| **Pays** | `Royaume-Uni`, `UK`, `fr` | `GB`, `GB`, `FR` (ISO 3166-1 alpha-2, hors ligne) |
| **Adresse postale (France)** | `8 bd du port amiens` | `["8 BOULEVARD DU PORT", "80000 AMIENS"]` (NF Z10-011) |

## Pourquoi ce node

- **Une décision par item.** Une valeur intransformable n'est jamais approchée : elle reste
  telle quelle et l'item est marqué — ou envoyé sur la sortie d'erreur, ou le node échoue,
  selon votre choix.
- **Chaque item dit ce qui a été fait.** Une trace `_format` liste chaque champ avec son statut
  et un code de diagnostic stable (`FT_*`) — jamais la donnée elle-même.
- **Les adresses sont vérifiées, pas devinées.** Le service de géocodage classe les candidats ;
  le node confronte ensuite le meilleur à la saisie — type et nom de voie, numéro, code postal,
  commune — et ne réécrit l'adresse que si la base nationale la confirme.
- **Les numéros de téléphone de tous les pays.** Les plans de numérotation de 245 territoires
  sont embarqués, générés depuis les métadonnées libphonenumber de Google : longueurs, préfixes
  nationaux et groupement propre à chaque pays.
- **Aucune dépendance à l'exécution.** Téléphone, casse et pays fonctionnent entièrement hors
  ligne. Seule l'adresse postale appelle un service : le service de géocodage gratuit de l'État.

## Installation sur n8n auto-hébergé

À partir de la version 1.0.1, téléchargez les **quatre fichiers** d’une même
[release GitHub](https://github.com/mixtrio-group/FormatTemplate/releases) dans un dossier vide.
Prenez le paquet compilé `.tgz`, `examples.zip`, `CHANGELOG.md` et `SHA256SUMS`. Ignorez les deux archives du code source.

Sauvegardez le dossier des nodes. Depuis le dossier de téléchargement, exécutez ces commandes
sous le compte de n8n (Linux, dossier utilisateur par défaut). Sous Docker, utilisez le volume
persistant de n8n.

```bash
set -e
sha256sum -c SHA256SUMS
set -- "$PWD"/*.tgz
test "$#" -eq 1
mkdir -p "$HOME/.n8n/nodes"
cd "$HOME/.n8n/nodes"
test -f package.json || echo '{"name":"installed-nodes","private":true}' > package.json
npm install --offline --legacy-peer-deps --ignore-scripts --no-audit --no-fund "$1"
```

Installez la même version sur le serveur principal et chaque worker, puis redémarrez n8n.
Décompressez `examples.zip` pour importer les workflows. Pour revenir en arrière, restaurez
le dossier sauvegardé sur chaque instance et redémarrez n8n.

## Essai hors ligne

1. Importez [offline.json](examples/offline.json) dans n8n et cliquez sur **Execute**.
2. Ouvrez **Format Template**. Dans **Fields to Format**, saisissez le chemin du champ, par exemple `customer.phone`, sans expression.
3. Comparez **Input** et **Output** dans la vue **Schema**. Le premier contact contient désormais `Jean-Pierre Dupont`, `03 20 00 00 00` et `GB`.

[![Données du contact, paramètres de Format Template et résultat dans n8n](docs/images/parameters.png)](docs/images/parameters.png)

Dépliez `_format.fields`. La deuxième entrée donne le chemin `customer.phone`, le type `phone` et le statut `ok`, sans recopier le numéro.

## Architecture interne

Chaque contact est traité séparément. Le moteur conserve l’ordre des entrées, même si les
vérifications d’adresse se terminent dans un ordre différent.

```mermaid
flowchart TD
  A["n8n · FormatTemplate.node.ts"] -->|typeVersion 6| B["executeV6.ts · vérification des paramètres"]
  B --> C["Moteur · 8 éléments en parallèle au maximum"]
  C --> D["Traitements locaux<br/>Casse · Téléphone · Pays"]
  C --> P["Adresse postale"]
  P -->|Requête géographique| G["Adaptateur de géocodage<br/>Cache · reprises · limite de débit"]
  G -->|HTTPS| I["IGN · Géoplateforme"]
  I -->|Résultats| P
  D --> T["Règles et diagnostics par champ"]
  P --> T
  T --> O["Sortie n8n dans l’ordre initial<br/>Données avec _format ou gestion des erreurs"]
```

Seul le traitement postal peut appeler le service de géocodage.
[Architecture détaillée](nodes/FormatTemplate/docs/ARCHITECTURE.md) · [Parcours d’un contact](docs/inside-format-template.md)

## En cas d'échec

| Politique | S'applique à | Choix |
|---|---|---|
| **On Field Error** | une valeur que la transformation refuse | marquer l'item (défaut), faire échouer l'item, garder en silence |
| **On Missing Field** | un chemin absent de l'item | marquer (défaut), ignorer, faire échouer l'item |
| **On Service Error** | le service d'adresse n'a pas répondu, malgré les reprises | faire échouer l'item (défaut — le node s'arrête, ou l'item part sur la sortie d'erreur quand n8n est réglé pour continuer), marquer l'item |

Une erreur de configuration — un chemin invalide, un masque cassé — fait échouer le node, avant
le premier item quand le réglage est écrit en dur. Avec *Continue On Fail* / la sortie d'erreur
de n8n, un item en échec sort sous la forme `{ error, details: { code, _format } }` — une adresse
que le service n'a pas pu vérifier ne part jamais sur la sortie de succès. Tous les
codes sont au [catalogue des diagnostics](nodes/FormatTemplate/docs/DIAGNOSTICS.md) (en anglais).

### Orienter les erreurs

Dans [error-output.json](examples/error-output.json), **On Field Error** fait échouer l’élément et la sortie d’erreur n8n est activée. Lors de cet essai isolé, le géocodeur était inaccessible. Les deux adresses ont donc suivi la branche **Error**.

![Les deux adresses passent par la sortie d’erreur quand le géocodeur est inaccessible](docs/images/routing.png)

Une indisponibilité du service laisse la validité de l’adresse inconnue. Examinez `details.code` avant de relancer la requête ou de demander une correction.

## Adresses postales : ce qui sort de votre instance

Seule la partie géographique de l'adresse — numéro, voie, code postal, commune — part vers le
service de géocodage de la Géoplateforme (IGN, `data.geopf.fr`), qui répond depuis la Base
Adresse Nationale (Licence Ouverte 2.0). Le destinataire, les compléments et les autres champs
de l'item ne sont jamais envoyés. Le node ne garde rien d'une exécution à l'autre. Une adresse
rattachée à une personne est une donnée personnelle : cet appel a sa place dans votre registre
des traitements. Détails : [guide de l'adresse postale](nodes/FormatTemplate/docs/fr/postal-address.md).

## Documentation

La documentation de référence est en anglais ; le guide de l'adresse postale existe aussi en
français.

| Document | Contenu |
|---|---|
| [Téléphone](nodes/FormatTemplate/docs/transforms/phone.md) · [Casse](nodes/FormatTemplate/docs/transforms/text-case.md) · [Pays](nodes/FormatTemplate/docs/transforms/country.md) · [Adresse postale](nodes/FormatTemplate/docs/fr/postal-address.md) | un guide par transformation |
| [Paramètres](nodes/FormatTemplate/docs/PARAMETERS.md) | chaque paramètre, son défaut, et le test qui prouve son effet |
| [Diagnostics](nodes/FormatTemplate/docs/DIAGNOSTICS.md) | chaque code `FT_*` : classe, sévérité, sens, conduite à tenir |
| [Migrer depuis la typeVersion 5](nodes/FormatTemplate/docs/MIGRATION-V5-V6.md) | ce qui change pour les workflows existants |
| [Architecture](nodes/FormatTemplate/docs/ARCHITECTURE.md) · [Décisions](nodes/FormatTemplate/docs/adr/README.md) | comment le node est construit, et pourquoi |

[Contribuer au projet](CONTRIBUTING.md)

## Licence et crédits

[MIT](LICENSE.md) © Mixtrio. Maintenu par Raphael Deret.

- Icône du node : `wand-sparkles` de [Lucide](https://lucide.dev) (licence ISC).
- Plans de numérotation téléphonique : dérivés des métadonnées de
  [libphonenumber](https://github.com/google/libphonenumber), Copyright (C) 2009 The
  Libphonenumber Authors, [licence Apache 2.0](LICENSES/Apache-2.0.txt) — voir [NOTICE](NOTICE).
- Données d'adresse : Base Adresse Nationale, par le service de géocodage de la Géoplateforme
  (Licence Ouverte 2.0).
- Norme postale : NF Z10-011, telle que publiée par La Poste.

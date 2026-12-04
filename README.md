<p align="center"><img src="Amenagement/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" width="120" alt="Icône Aménagement"></p>

<h1 align="center">Aménagement</h1>
<p align="center"><b>Plans d'intérieur 2D à l'échelle réelle pour iPhone et iPad</b></p>

<p align="center">
  <a href="https://github.com/arthur-pbty/appAmenagement/actions/workflows/ios.yml"><img src="https://github.com/arthur-pbty/appAmenagement/actions/workflows/ios.yml/badge.svg" alt="Build iOS"></a>
  <img src="https://img.shields.io/badge/iOS-17%2B-blue" alt="iOS 17+">
  <img src="https://img.shields.io/badge/Swift-5.9%2B-orange" alt="Swift 5.9+">
  <img src="https://img.shields.io/badge/SwiftUI-native-informational" alt="SwiftUI">
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-MIT-green" alt="Licence MIT"></a>
</p>

> **Télécharger** : l'IPA (non signé) de chaque version est disponible dans les [Releases](https://github.com/arthur-pbty/appAmenagement/releases), et celui de chaque commit dans l'onglet [Actions](https://github.com/arthur-pbty/appAmenagement/actions) (section *Artifacts*). Voir [Installer l'IPA](#installer-lipa-non-signé).

Application iOS native pour reproduire une maison ou un appartement **en plan 2D vu strictement du dessus**, puis y placer des meubles à leurs **dimensions réelles**, comme sur un plan d'architecte.

- Logements → pièces (dimensions intérieures exactes, murs, sol, hauteur sous plafond)
- Portes (largeur, position, charnières, sens d'ouverture avec arc de débattement), fenêtres, baies vitrées, radiateurs, éléments fixes
- Bibliothèque personnelle de meubles (40 meubles fournis, 7 catégories, recherche, favoris, création, modification, duplication, suppression)
- Éditeur 2D : glisser-déposer, pincement, déplacement à deux doigts, poignées de rotation et de redimensionnement, sélection multiple, verrouillage, annuler/rétablir
- Magnétisme intelligent (murs, coins, bords des meubles, axes d'alignement), grille 1/5/10 cm
- Cotes en direct (murs gauche/droit/haut/bas, meuble voisin, porte la plus proche)
- Détection des problèmes : sortie de pièce, chevauchement, porte bloquée, fenêtre ou radiateur encombré, passage étroit, éléments trop proches (bloquant / avertissement / information)
- Plusieurs dispositions par pièce (création, renommage, duplication, suppression, comparaison, restauration)
- Export PNG et PDF A4 (avec ou sans grille, cotes, légende), feuille de partage iOS
- 100 % hors ligne, sans compte, sauvegarde automatique, mode clair et sombre

---

## 1. Technologies

| Domaine | Choix |
|---|---|
| Langage | Swift 5.9+ (mode de langage Swift 5) |
| Interface | SwiftUI (iOS 17+), `NavigationStack`, `TabView`, `Form`, sheets, `ContentUnavailableView` |
| Dessin 2D | SwiftUI `Canvas` + `Path` + Core Graphics (vectoriel, net à tous les zooms) |
| Gestes | `UIGestureRecognizer` (pincement ancré, déplacement à deux doigts) via `UIViewRepresentable` |
| État | Observation (`@Observable`) |
| Persistance | Fichiers JSON versionnés, écriture atomique + sauvegarde `.bak` (voir § 3.3) |
| Tests | XCTest (package `PlanCore` + tests d'application sur simulateur) |
| CI/CD | Codemagic (`codemagic.yaml`) |

**Cible : iOS 17.0** (iPhone et iPad). C'est la version minimale pour `@Observable`, `ContentUnavailableView` et les `onChange` à deux paramètres. Elle couvre l'immense majorité des iPhone en service.

Aucune dépendance externe : le projet n'utilise que les frameworks Apple et un package local.

## 2. Organisation des dossiers

```
.
├── .github/workflows/ios.yml       CI GitHub Actions (tests + IPA non signé)
├── Amenagement.xcodeproj/          Projet Xcode (dossiers synchronisés, Xcode 16 ou plus)
│   └── xcshareddata/xcschemes/     Scheme partagé « Amenagement » (requis par la CI)
├── Amenagement/                    Application iOS
│   ├── App/                        Point d'entrée, onglets, écran de lancement
│   ├── Services/                   AppStore (source de vérité + sauvegarde auto), persistance, haptique, partage
│   ├── ViewModels/                 EditorViewModel (gestes, sélection, magnétisme, historique)
│   ├── Drawing/                    Moteur de rendu du plan (PlanRenderer, PlanTheme)
│   ├── Components/                 Champs de longueur, vignettes vectorielles, nuancier…
│   ├── Views/
│   │   ├── Projects/               Logements, pièces, formulaire pièce/ouvertures, vue d'ensemble
│   │   ├── Editor/                 Éditeur, gestes, panneau de sélection, inspecteur, dispositions
│   │   ├── Library/                Bibliothèque, sélecteur, formulaire meuble
│   │   ├── Export/                 Export PNG / PDF
│   │   └── Settings/               Réglages
│   └── Resources/Assets.xcassets   Icône, couleur d'accent, couleur de lancement
├── AmenagementTests/               Tests de l'app (ViewModel de l'éditeur, persistance)
├── Packages/PlanCore/              Package Swift indépendant de l'interface
│   ├── Sources/PlanCore/
│   │   ├── Geometry/               Vec2, Rect2, OrientedBox, polygones/SAT, Viewport, unités
│   │   ├── Models/                 Project, Room, Opening, RoomLayout, FurnitureDefinition/Item, réglages
│   │   ├── Services/               Validator, SnapEngine, MeasurementEngine, LayoutEditor, UndoHistory, PlanRepository, catalogue
│   │   └── Drawing/                Dessins vectoriels vus du dessus de chaque meuble (primitives)
│   └── Tests/PlanCoreTests/        66 tests unitaires
├── Config/Info.plist               Clés Info.plist complémentaires (écran de lancement…)
├── codemagic.yaml                  Workflows CI/CD
├── project.yml                     Plan B : régénération du projet avec XcodeGen
└── LICENSE                         Licence MIT
```

## 3. Architecture

### 3.1 Séparation cœur / interface
Tout le métier vit dans **`PlanCore`**, un package Swift **sans dépendance à SwiftUI ni UIKit**. Il contient la géométrie, les modèles, la validation, le magnétisme, les cotes, l'historique, la persistance et les dessins des meubles. Il est testable partout (macOS, Linux, CI) et réutilisable.

L'application (`Amenagement/`) ne fait que présenter les données, capter les gestes et dessiner.

### 3.2 Moteur géométrique
- **Repère monde en centimètres**, origine au coin intérieur haut-gauche de la pièce, X vers la droite, **Y vers le bas** (comme l'écran : aucune inversion d'axe, donc aucune source d'erreur).
- **`Viewport`** : `écran = monde × échelle + décalage`, une seule échelle pour X et Y (les proportions sont toujours conservées). Le zoom est ancré sous les doigts : le point du plan touché ne bouge pas.
- **Rotations** en degrés (sens horaire), normalisées dans [0, 360). Les rotations multiples (sélection de groupe) sont arrondies au millionième pour éviter la dérive.
- **Collisions exactes** par le théorème des axes séparateurs, y compris pour des meubles tournés. Les cercles sont approchés par un polygone **circonscrit** à 48–64 côtés (erreur < 0,12 % du rayon, l'emprise n'est jamais sous-estimée).
- **Pièces** : contour polygonal (`outline`). La V1 crée des rectangles, mais le moteur (murs, normales, point dans polygone même concave, offset des murs) gère déjà les pièces en L et les polygones.
- **Magnétisme** : le seuil est défini en **points d'écran** et converti en cm selon le zoom, donc l'attraction est la même à tous les niveaux de zoom.

### 3.3 Persistance (pourquoi pas SwiftData ?)
Les données sont des structures `Codable` (types valeur) enregistrées en JSON dans `Application Support/Amenagement/` :
- un fichier par logement (`projects/<id>.json`), plus `library.json` et `settings.json` ;
- **écriture atomique** : un fichier n'est jamais à moitié écrit ;
- **copie `.bak`** de la version précédente, utilisée automatiquement si le fichier principal est illisible ;
- un fichier illisible est **mis de côté** (`.corrupt-<date>.json`), jamais écrasé ;
- **enveloppe versionnée** (`schemaVersion`) avec point d'entrée de migration ; un fichier provenant d'une version future est refusé sans être modifié ;
- décodage tolérant des réglages (les nouvelles clés prennent leur valeur par défaut) ;
- **sauvegarde automatique** différée (≈ 0,7 s) sur un `actor` hors du fil principal, plus une écriture immédiate dès que l'app passe en arrière-plan.

Ce choix rend la sauvegarde et le rechargement **testables sans simulateur**. Le modèle valeur se prête aussi naturellement à l'historique par instantanés (annuler/rétablir). Il permet enfin l'export « sauvegarde des données » d'un logement en JSON.

### 3.4 Bibliothèque et instances
Un meuble placé (`FurnitureItem`) ne stocke que la référence à sa définition, sa position, sa rotation et d'éventuelles **surcharges** (dimensions, couleur, nom propres à ce plan). Retirer un meuble d'un plan ne touche jamais la bibliothèque. Supprimer une définition encore utilisée l'**archive** (elle disparaît de la bibliothèque, mais les plans restent intacts).

### 3.5 Dispositions
Une pièce contient plusieurs `RoomLayout` (positions des meubles uniquement). Les dimensions de la pièce, les ouvertures et la bibliothèque sont partagées, donc rien n'est dupliqué inutilement.

## 4. Ouvrir et compiler en local (Mac)

Prérequis : macOS avec **Xcode 16 ou plus récent** (le projet utilise le format « dossiers synchronisés » d'Xcode 16).

```bash
git clone <votre-dépôt> && cd <votre-dépôt>
open Amenagement.xcodeproj
```
1. Sélectionnez le scheme **Amenagement** et un simulateur iPhone.
2. `⌘R` pour lancer, `⌘U` pour les tests.
3. Pour un vrai iPhone : cible *Amenagement* › *Signing & Capabilities* › cochez *Automatically manage signing* et choisissez votre *Team*.

En ligne de commande :
```bash
# Compilation simulateur, sans signature
xcodebuild -project Amenagement.xcodeproj -scheme Amenagement \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build

# Tests de l'application (adaptez le nom du simulateur : xcrun simctl list devices available)
xcodebuild -project Amenagement.xcodeproj -scheme Amenagement \
  -destination 'platform=iOS Simulator,name=iPhone 16' test
```

**Si une future version d'Xcode refusait d'ouvrir le projet**, régénérez-le avec le plan B :
```bash
brew install xcodegen
mv Amenagement.xcodeproj Amenagement.xcodeproj.bak
xcodegen generate
```

## 5. Exécuter les tests

```bash
# Cœur métier (géométrie, collisions, magnétisme, cotes, dispositions, sauvegarde) : macOS ou Linux
cd Packages/PlanCore && swift test

# Application (ViewModel de l'éditeur, gestes, zoom, historique, persistance) : simulateur iOS
xcodebuild -project Amenagement.xcodeproj -scheme Amenagement \
  -destination 'platform=iOS Simulator,name=iPhone 16' test
```

Couverture des tests du cœur (66 tests) :
- conversions centimètres ⇄ points et monde ⇄ écran, zoom ancré, bornes de zoom, cadrage ;
- dimensions après rotation, rotations répétées, coins d'un rectangle tourné ;
- chevauchements (y compris tournés et circulaires), contact bord à bord, tapis superposables ;
- sorties de pièce (y compris pièce en L), porte bloquée, dégagement de porte, radiateur, fenêtre, passages étroits paramétrables ;
- magnétisme murs/coins/meubles/alignements/grille, seuil dépendant du zoom ;
- cotes (distances aux murs, après rotation, au voisin, à la porte) ;
- déplacement, verrouillage, duplication, suppression, rotation de groupe, redimensionnement par instance, sélection par point et par rectangle, annuler/rétablir ;
- création, duplication, renommage, suppression, restauration de dispositions ;
- sauvegarde et rechargement, réglages tolérants, récupération après corruption, refus d'un format futur, suppression ;
- tous les dessins de meubles restent dans leur emprise réelle.

Tests d'application (11) : glisser-déposer qui modifie les données réelles, même distance physique à tous les zooms, sélection et désélection, appui long et sélection multiple, déplacement de groupe, rotations répétées et annuler/rétablir, poignée de rotation aimantée, duplication et suppression sans toucher la bibliothèque, dispositions indépendantes, cadrage après zoom, persistance après relance.

## 6. Bundle Identifier

Valeur actuelle : **`com.appamenagement.planner`** (tests : `com.appamenagement.planner.tests`).

Il doit être **unique** et vous appartenir. Pour le changer, remplacez la valeur aux trois endroits suivants :
1. `Amenagement.xcodeproj/project.pbxproj` → `PRODUCT_BUNDLE_IDENTIFIER` (2 lignes pour l'app, 2 pour les tests), ou bien dans Xcode › cible › *Signing & Capabilities* ;
2. `codemagic.yaml` → `bundle_identifier` (workflows `ios-adhoc` et `ios-release`) ;
3. `project.yml` (si vous utilisez le plan B).

Le nom affiché sous l'icône est « Aménagement » (`INFOPLIST_KEY_CFBundleDisplayName`).

## 7. Intégration continue GitHub Actions

Le workflow [`.github/workflows/ios.yml`](.github/workflows/ios.yml) tourne sur un Mac GitHub à chaque push sur `main` et à chaque pull request :
1. sélection de la version stable d'Xcode la plus récente ;
2. tests du moteur `PlanCore` (`swift test`) ;
3. tests de l'application sur simulateur iPhone ;
4. archive Release **non signée** puis IPA `Amenagement-unsigned.ipa`, publié comme artifact avec les journaux de build.

Aucun secret n'est nécessaire. Le `.gitignore` exclut les dossiers de build et tous les fichiers de signature (`*.p12`, `*.p8`, `*.mobileprovision`…).

### Installer l'IPA non signé
Un IPA non signé ne s'installe pas directement. Pour l'installer sur votre iPhone avec un identifiant Apple gratuit, re-signez-le avec [Sideloadly](https://sideloadly.io) ou [AltStore](https://altstore.io). Avec un compte gratuit, Apple limite la validité à 7 jours. Pour un IPA signé un an, utilisez Codemagic (§ 8) avec un compte Apple Developer.

## 8. Codemagic

### 8.1 Les trois workflows (`codemagic.yaml`)
| Workflow | Signature | Compte Apple | Résultat |
|---|---|---|---|
| `ios-ci` | aucune | non requis | tests du cœur + tests de l'app sur simulateur + archive Release **non signée** + `Amenagement-unsigned.ipa` (non installable tel quel) |
| `ios-adhoc` | Ad Hoc | payant requis | `.ipa` installable sur les iPhone **enregistrés** dans votre compte |
| `ios-release` | App Store | payant requis | `.ipa` envoyé sur App Store Connect (TestFlight) ; se déclenche sur un tag `v*` |

Tous les workflows utilisent `xcode: latest`, la machine `mac_mini_m2` et une durée maximale de 60 min.

### 8.2 Premier build (sans compte Apple)
1. Allez sur https://codemagic.io/start/ et connectez-vous avec GitHub, GitLab ou Bitbucket.
2. **Add application** › choisissez votre fournisseur Git › autorisez l'accès › sélectionnez le dépôt.
3. Type de projet : **iOS App** (ou *Other*), puis **Finish: Add application**. Codemagic détecte `codemagic.yaml` à la racine.
4. Dans l'application : **Start new build** › branche `main` › workflow **iOS — compilation et tests (non signé)** › **Start new build**.
5. À la fin, l'onglet **Artifacts** contient l'archive non signée, les rapports de tests et les journaux `xcodebuild` ; l'onglet **Tests** affiche les résultats.

### 8.3 Signature Apple (pour un IPA installable)
Prérequis :
- **Compte Apple Developer Program** (99 €/an) : https://developer.apple.com/programs/ ;
- rôle **Admin** (ou App Manager) sur App Store Connect pour créer la clé API.

**A. Enregistrer l'identifiant d'app** : https://developer.apple.com/account/resources/identifiers › **+** › *App IDs* › *App* › Description « Aménagement », *Bundle ID* **Explicit** = votre identifiant (§ 6) › *Continue* › *Register*.

**B. Créer la clé API App Store Connect** : https://appstoreconnect.apple.com/access/integrations/api › onglet *Team Keys* › **+** › nom « Codemagic », accès **App Manager** › *Generate*. Notez l'**Issuer ID** (en haut) et le **Key ID**, puis **téléchargez le fichier `.p8`**. Il n'est téléchargeable qu'une fois : ne le placez jamais dans le dépôt.

**C. Déclarer la clé dans Codemagic** : *Team settings* (ou *User settings*) › **Team integrations** › **Developer Portal** › *Manage keys* › **Add key** :
- *App Store Connect API key name* : **`codemagic_asc`** (nom attendu par `codemagic.yaml` ; si vous en choisissez un autre, modifiez `integrations: app_store_connect:` dans le YAML) ;
- *Issuer ID*, *Key ID*, puis le fichier `.p8` › **Save**.

**D. Certificat de signature** : *Team settings* › **codemagic.yaml settings** › **Code signing identities** › onglet **iOS certificates** › **Generate certificate**. Choisissez la clé `codemagic_asc` et le type **Apple Distribution**, puis *Create certificate*. Codemagic le conserve chiffré. Si vous avez déjà un certificat `.p12`, utilisez plutôt *Upload certificate*.

**E. Profils de provisionnement** : onglet **iOS provisioning profiles** › **Fetch profiles**. Codemagic peut aussi les créer automatiquement au build grâce à `ios_signing` dans le YAML. Pour un profil **App Store**, rien d'autre n'est requis. Pour **Ad Hoc**, enregistrez d'abord les UDID de vos iPhone dans https://developer.apple.com/account/resources/devices.

**F. (Pour `ios-release`) Créer la fiche de l'app** : App Store Connect › *Apps* › **+** › *Nouvelle app* › plateforme iOS, nom, langue, **Bundle ID** créé en A, SKU libre. Ouvrez ensuite *Informations sur l'app* et copiez l'**Apple ID** (nombre à 10 chiffres). Remplacez `APP_STORE_APPLE_ID: "0000000000"` dans `codemagic.yaml`.

### 8.4 Lancer un build signé
- **Ad Hoc** : *Start new build* › workflow **iOS — IPA Ad Hoc (signé)**.
- **App Store / TestFlight** : *Start new build* › **iOS — App Store / TestFlight (signé)**, ou poussez un tag :
  ```bash
  git tag v1.0.0 && git push origin v1.0.0
  ```
  Pour que le build soit soumis automatiquement aux testeurs TestFlight, passez `submit_to_testflight: true` dans le YAML.

Le numéro de build est mis à jour automatiquement avec `agvtool` (`VERSIONING_SYSTEM = apple-generic` est configuré). La version affichée se règle via `MARKETING_VERSION` (1.0).

### 8.5 Où récupérer l'IPA ?
- Dans Codemagic : page du build › onglet **Artifacts** › `Amenagement.ipa` (fichier produit dans `build/ios/ipa/` sur la machine de build). Les journaux sont dans `/tmp/xcodebuild_logs/*.log`, les symboles dans `*.dSYM`.
- `ios-ci` produit `build/unsigned/Amenagement-unsigned.ipa` : **non signé**, il sert uniquement à vérifier le paquet ou à le re-signer.
- Installer un IPA Ad Hoc : partagez le lien d'installation proposé par Codemagic, ou glissez l'IPA sur l'iPhone dans *Apple Configurator* ou dans le Finder (appareil branché).

### 8.6 Variables et secrets
Aucun secret n'est requis dans le YAML : la clé API et les certificats sont gérés par les intégrations chiffrées de Codemagic. Si vous ajoutez un secret (par exemple pour une notification), créez-le dans *Application* › **Environment variables**, cochez **Secret**, rangez-le dans un groupe, puis référencez ce groupe dans le workflow :
```yaml
environment:
  groups:
    - mon_groupe
```

## 9. Utilisation de l'éditeur

| Geste | Action |
|---|---|
| Toucher un meuble | Le sélectionner |
| Glisser un meuble | Le déplacer (magnétisme, repères roses, cotes en direct) |
| Glisser le fond (1 doigt) ou 2 doigts | Déplacer le plan |
| Pincer | Zoomer autour des doigts |
| Double toucher | Zoom avant |
| Appui long sur un meuble | Sélection multiple (puis touchez d'autres meubles, ou glissez le fond pour un rectangle de sélection) |
| Poignée ronde ↻ | Rotation libre au degré près, aimantée au pas choisi (15° par défaut) |
| Poignée carrée | Redimensionner ce meuble (sans modifier la bibliothèque) |

La barre de sélection permet de pivoter de ±90° ou du pas choisi, dupliquer, verrouiller, modifier et supprimer. L'inspecteur permet de saisir précisément l'angle, les dimensions et la position, et de changer la couleur.

## 10. État de vérification

- ✅ **PlanCore** : 66/66 tests réussis (`swift test`, macOS et Linux).
- ✅ **Application** : compilée avec Xcode 26.6 sans erreur ni avertissement Swift ; 11/11 tests d'application réussis sur simulateur iPhone (GitHub Actions).
- ✅ **Archive Release** (`generic/platform=iOS`) et IPA non signé produits par la CI.
- ⚠️ Les workflows **signés** Codemagic (`ios-adhoc`, `ios-release`) n'ont pas encore été exécutés : ils nécessitent un compte Apple Developer configuré (§ 8.3).

## 11. Évolutions préparées par l'architecture
- Pièces en L et polygonales : le modèle `Room.outline` et tout le moteur (murs, validation, magnétisme, rendu) les gèrent déjà ; il reste à ajouter l'éditeur de contour.
- Formes de meubles personnalisées : ajouter un cas à `FurnitureShape` et son emprise dans `PlacedFurniture.footprint`.
- Plan global du logement : ajouter une position par pièce dans `Project`.
- Migrations de format : `PlanRepository.migrate(_:from:)`.

## Licence

Distribué sous licence [MIT](LICENSE).

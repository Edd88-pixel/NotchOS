# NotchOS Mini

Utilitaire macOS natif (Swift, SwiftUI, AppKit) qui transforme l'encoche du MacBook Pro en Dynamic Island : lecture en cours, étagère de fichiers, vidéo, capture d'écran, minuteur.

## Construire et lancer

```sh
./scripts/build-app.sh      # produit build/NotchOS.app, signée avec l'identité « Apple Development »
open build/NotchOS.app
```

Pour l'installer dans Applications et l'ouvrir à chaque connexion :

```sh
./scripts/install.sh
```

Une autre identité de signature peut être fournie avec `NOTCHOS_SIGN_IDENTITY`. Garder la même identité d'un build à l'autre conserve les autorisations macOS (Enregistrement de l'écran).

## Tests et rendus

```sh
swift test
swift build && .build/debug/NotchSnapshots <dossier> build/NotchOS.app   # rend chaque état en PNG
```

## Structure

- `Sources/NotchOS` : point d'entrée de l'app.
- `Sources/NotchKit/Core` : fenêtre, géométrie de l'encoche, état, survol, mouvement.
- `Sources/NotchKit/UI` : surface, vues compacte et dépliée, composants.
- `Sources/NotchKit/Features` : Musique, Fichiers, Vidéo, Capture, Utilitaires.
- `Sources/NotchKit/Settings` : préférences.
- `Helpers/NowPlayingBridge` : petit pont MediaRemote chargé par `/usr/bin/perl`. Depuis macOS 15.4, seuls les clients signés par Apple peuvent lire les informations de lecture.
- `Sources/NotchSnapshots` : outil de développement, non embarqué dans l'app.

## Vidéo

Dans l’encoche, sélectionnez la caméra vidéo. Tracez une zone sur l’écran de l’encoche (Échap pour annuler), choisissez une fenêtre dans le sélecteur macOS ou cliquez sur Écran pour filmer tout l’écran de l’encoche. Le pointeur et les clics sont visibles. Aucun son n’est enregistré.

Le compteur apparaît dans l’encoche. Revenez dessus puis cliquez sur Arrêter. Les flèches et le défilement horizontal sur la miniature permettent de parcourir les vidéos, de la plus récente à la plus ancienne. Les actions du panneau concernent la vidéo affichée. Les fichiers restent dans `~/Movies/NotchOS` jusqu’à leur suppression.

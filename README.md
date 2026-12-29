# Mes tâches — HAI912I · TP 2 (Données distantes : REST, état asynchrone et architecture)

## 1. Projet

**Mes tâches** est un gestionnaire de tâches personnel développé en Flutter / Dart dans le cadre du TP 2 de l'UE *HAI912I — Développement mobile avancé, IoT et embarqué* (Université de Montpellier, 2026–2027).

Dans cette version, les tâches ne résident plus en mémoire locale : elles sont lues et modifiées de manière asynchrone sur un **service REST distant** (`serveur_taches`), avec décodage/encodage JSON strictement typé, classification scellée des erreurs, séparation en couches (Vue → ViewModel → Dépôt → Service HTTP) et source de vérité unique partagée via `provider`.

### Membres du groupe
- **CANI Nicolas — 22112854 — Parcours IASD**
- **JOIGNEAULT Clément — 22203471 — Parcours IASD**
- **HALABLIAN Hugo — 22108781 — Parcours IASD**

### Fonctionnalités réalisées
- **Contrat modèle & JSON (§ 4.1, A3, A4)** : conservation intégrale du contrat public du TP 1 (`Priorite`, `Echeance` scellée, `Tache`, `tacheDepuisJson`, `libelleEcheance`, `estEnRetard`, `bilan`, `aFaire`) et ajout de `tacheVersJson(Tache)`.
- **Client HTTP sans état (`ServiceTaches`, A2–A4)** : injection de `http.Client` et de l'URL issue de `TACHES_URL` (`adresseTaches`), décodage UTF-8 explicite (`utf8.decode(bodyBytes)`), délai d'attente de 5 s, opérations `GET`, `POST` (sans `id`, statut `201`), `PUT` (statut `200`) et `DELETE` (statut `204`).
- **Quatre familles d'échecs typés (`ErreurTaches`, A4)** : classe scellée distinguant `ErreurTransport` (serveur arrêté / délai dépassé), `ErreurRefus` (400 / 404 avec message `erreur` du service), `ErreurPanneServeur` (5xx) et `ErreurReponseIllisible` (UTF-8/JSON invalide ou hors contrat), avec messages utilisateur centralisés dans `messagePourErreur`.
- **Architecture en couches et injection à la racine (B1–B3)** : interface `DepotTaches` (`DepotTachesDistant` en production, `FauxDepot` dans les tests), `TachesViewModel` (`ChangeNotifier` pur sans dépendance HTTP ni widgets), quatre états scellés `EtatTaches` (`EtatChargement`, `EtatVide`, `EtatDonnees`, `EtatErreur` avec bouton *Réessayer*), rafraîchissement par bouton ou *pull-to-refresh*, lecture réactive (`watch` / `select` dans `build`, `read` dans les rappels).
- **Opérations confirmées et protection anti-rebond (C1–C3)** : création via formulaire validé (maintenu ouvert avec ses saisies en cas de refus `400` ou d'échec), coche/décoche depuis la liste et le détail, suppression par geste `Dismissible` (`confirmDismiss`) ou depuis le détail (fermeture après `204`), verrouillage par tâche pendant toute requête en cours.
- **Bonus réalisés (Partie E)** :
  - **E1 — Réessai automatique avec délai croissant** : jusqu'à 3 réessais automatiques sur les lectures (`GET`) échouant par transport ou panne `5xx` (délais doublés : 500 ms, 1 000 ms, 2 000 ms), indication visuelle *« Nouvelle tentative (n/3)… »*, délais injectables pour des tests instantanés.
  - **E2 — Mise à jour optimiste avec retour arrière** : mode optimiste activable depuis la barre d'application (`Icons.bolt`) ou par paramètre du ViewModel, appliquant la coche immédiatement et restaurant l'état précédent avec `SnackBar` explicative en cas d'échec.
  - **E3 — Modifier une tâche** : édition complète depuis le détail ouvrant `EcranFormulaire` pré-rempli et remplaçant la tâche sur le service (`PUT /taches/{id}`).

---

## 2. Organisation du code

```text
mes_taches/
├── lib/
│   ├── main.dart                         # Point d'entrée unique : adresseTaches (TACHES_URL) et injection MultiProvider
│   ├── modele/
│   │   └── taches.dart                   # Modèle métier pur Dart (contrat TP 1 + tacheVersJson)
│   ├── donnees/
│   │   ├── erreurs.dart                  # Classe scellée ErreurTaches (4 familles) et messagePourErreur
│   │   ├── service_taches.dart           # Client HTTP sans état (GET, POST, PUT, DELETE, UTF-8, délai 5 s)
│   │   └── depot_taches.dart             # Interface abstraite DepotTaches et implémentation DepotTachesDistant
│   ├── etat/
│   │   ├── etat_taches.dart              # Classe scellée EtatTaches (4 états), FiltreTaches et TriTaches
│   │   └── taches_vm.dart                # TachesViewModel (ChangeNotifier : état partagé, CRUD, E1, E2, E3)
│   ├── ecrans/
│   │   ├── ecran_accueil.dart            # Écran de liste Stateless : switch exhaustif sur les 4 états, Master-Detail
│   │   ├── ecran_detail.dart             # Écran de détail Stateless : lecture par id sur la source partagée
│   │   └── ecran_formulaire.dart         # Formulaire validé de création (POST) et modification (PUT, bonus E3)
│   └── widgets/
│       ├── tuile_tache.dart              # Tuile Stateless avec verrouillage pendant une opération en cours
│       └── detail_tache_contenu.dart     # Contenu de détail partagé entre mobile et vue large (>= 840 px)
├── test/
│   ├── modele_test.dart                  # Tests unitaires du modèle TP 1 et de tacheVersJson (aller-retour JSON)
│   ├── service_taches_test.dart          # Tests D1 du client HTTP avec MockClient (sans serveur ni réseau)
│   ├── faux_depot.dart                   # Doublure de test implémentant DepotTaches en mémoire
│   ├── taches_vm_test.dart               # Tests unitaires D2 & E1–E3 du TachesViewModel avec FauxDepot
│   ├── ecrans_test.dart                  # Tests de widgets ciblés (TuileTache, DetailTacheContenu, états vides, tris)
│   └── widget_test.dart                  # Tests d'intégration de widgets sans réseau (4 états, Réessayer, C1–C3, E1–E3)
├── analysis_options.yaml                 # Configuration de l'analyseur statique (flutter_lints)
├── pubspec.yaml                          # Métadonnées et dépendances (http, provider)
└── README.md                             # Documentation d'installation, de configuration et d'exécution
```

---

## 3. Technologies

- **Flutter & Dart** : interface déclarative multiplateforme (Material 3) et langage fortement typé (classes scellées, filtrage par motifs exhaustif, enregistrements).
- **`http` (`^1.7.0`)** : client HTTP multiplateforme (Web et natif) et `package:http/testing.dart` (`MockClient`) pour tester le service HTTP sans réseau.
- **`provider` (`^6.1.6`)** : injection de dépendances (`Provider<DepotTaches>`) et exposition réactive du `ChangeNotifier` (`ChangeNotifierProvider<TachesViewModel>`, `watch`, `select`, `read`).
- **`flutter_test` & `flutter_lints` (`^6.0.0`)** : tests unitaires, tests de widgets hors réseau et analyse statique stricte.

---

## 4. Environnement

- **Système d'exploitation** : Windows 11 / Ubuntu 24.04 LTS
- **Versions Flutter & Dart (`flutter --version`)** :
  ```text
  Flutter 3.50.1 • channel stable • https://github.com/flutter/flutter.git
  Framework • revision ae9b586f34
  Tools • Dart 3.14.0 • DevTools 2.61.0
  ```
  *(Compatible avec toute version Flutter stable ≥ 3.47.0 / Dart ≥ 3.13.0).*
- **Environnement de développement** : Visual Studio Code / Android Studio avec les extensions officielles **Flutter** et **Dart**.

---

## 5. Service REST local et configuration de l'adresse (`TACHES_URL`)

### Lancer le service fourni (`serveur_taches`)
Dans un **premier terminal** laissé ouvert, placez-vous dans le dossier du projet serveur fourni sur Moodle :

```bash
cd serveur_taches
dart pub get
dart run bin/serveur_taches.dart
```

Options utiles du serveur :
- `--port 8081` : écouter sur un autre port (défaut : `8080`).
- `--latence 1500` : ajouter 1,5 s de délai à chaque requête sur `/taches`.
- `--vide` : démarrer avec une collection vide.
- `--hote 0.0.0.0` : accepter les connexions depuis un téléphone réel sur le réseau local.
- Scénarios pilotables par HTTP : `/scenario/normal`, `/scenario/lent`, `/scenario/bloque`, `/scenario/erreur`, `/scenario/invalide`, `/scenario/inattendu`, `/vider`, `/reinitialiser`.

### Donner l'adresse du service à l'application (`TACHES_URL`)
L'adresse du service est définie en un seul endroit (`adresseTaches` dans `lib/main.dart`) via `String.fromEnvironment('TACHES_URL', defaultValue: 'http://localhost:8080/')` :

- **Web (Chrome, port par défaut 8080)** :
  ```bash
  flutter run -d chrome
  ```
- **Web (Chrome, port personnalisé 8081)** :
  ```bash
  flutter run -d chrome --dart-define=TACHES_URL=http://localhost:8081/
  ```
  *(En Web, l'application Flutter est servie depuis un port distinct de `8080` : le navigateur applique la politique Same-Origin et exige les en-têtes CORS `Access-Control-Allow-Origin` ainsi que la réponse `204` aux pré-requêtes `OPTIONS` envoyées par le service).*
- **Émulateur Android** (`10.0.2.2` désigne la machine hôte depuis l'émulateur ; le trafic HTTP local de débogage est autorisé dans `android/app/src/debug/AndroidManifest.xml`) :
  ```bash
  flutter run --dart-define=TACHES_URL=http://10.0.2.2:8080/
  ```
- **Téléphone Android réel** :
  - En USB : exécuter `adb reverse tcp:8080 tcp:8080` puis `flutter run` (l'adresse `http://localhost:8080/` est redirigée).
  - En Wi-Fi : lancer le serveur avec `--hote 0.0.0.0` et lancer l'application avec `--dart-define=TACHES_URL=http://<IP_LOCALE_PC>:8080/`.

---

## 6. Installation depuis une copie propre

Depuis le dossier `mes_taches` (idéalement placé dans un chemin court, sans accents) :

```bash
# 1. Régénérer si nécessaire les dossiers de plateformes (web/, android/) sans toucher à lib/ ni test/
flutter create --platforms=web,android .

# 2. Installer les dépendances
flutter pub get
```

---

## 7. Exécution, analyse, tests et construction

```bash
# Vérifier le formatage du code
dart format lib test

# Vérifier l'analyse statique (0 erreur, 0 avertissement)
flutter analyze

# Exécuter toute la suite de tests (sans serveur réel ni réseau)
flutter test

# Construire l'application Web de production
flutter build web

# Lancer l'application dans Chrome face au serveur local
flutter run -d chrome --dart-define=TACHES_URL=http://localhost:8080/
```

### Couverture de la suite de tests (`flutter test`)
Aucun test ne dépend du réseau ni d'un serveur lancé :
- **`test/modele_test.dart`** : modèle immuable du TP 1, `tacheDepuisJson` et `tacheVersJson` (aller-retour JSON avec/sans échéance et note, rejet de `Hebdomadaire`).
- **`test/service_taches_test.dart` (D1)** : `ServiceTaches` face à un `MockClient` (`GET` liste et détail en UTF-8, refus `400`/`404`, panne `500`, JSON tronqué, UTF-8 invalide, réponses hors contrat, `ClientException`, dépassement de délai, `POST` sans `id` renvoyant `201`, `PUT` `200`, `DELETE` `204`).
- **`test/taches_vm_test.dart` (D2 & E1–E3)** : `TachesViewModel` face à `FauxDepot` (suites d'états `EtatChargement → EtatDonnees / EtatVide / EtatErreur`, coche confirmée/refusée, anti-double clic, création, suppression, réessais automatiques E1 avec délais doublés injectés, coche optimiste avec retour arrière E2, modification E3).
- **`test/ecrans_test.dart` & `test/widget_test.dart` (D2 & UI)** : affichage des quatre états, bouton *Réessayer* rechargeant la liste, indicateur de réessai E1, filtres, tris, regroupement par échéance, création acceptée/refusée (formulaire maintenu ouvert), coche depuis la liste et le détail, suppression, mode optimiste E2, modification E3, vue adaptative Master-Detail (≥ 840 px) et absence de débordement de 360 px à 1 280 px.

---

## 8. Limites

- Les données du serveur fourni `serveur_taches` vivent en mémoire côté serveur : elles persistent lorsque l'on relance l'application cliente, et reviennent aux six tâches initiales lorsque l'on redémarre le processus serveur.
- Conformément au contrat REST (§ 4.1), le serveur distant ne gère pas les échéances récurrentes hebdomadaires (`tacheVersJson` lève `ArgumentError` et le formulaire ne propose que *Aucune* ou *Date précise*).

---

## 9. Liens

- **Dépôt Git** : [À COMPLÉTER : URL du dépôt Git TP 2]
- **Vidéo de démonstration** : [À COMPLÉTER : `video/demonstration.mp4` ou URL externe]

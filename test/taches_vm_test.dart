import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mes_taches/donnees/erreurs.dart';
import 'package:mes_taches/etat/etat_taches.dart';
import 'package:mes_taches/etat/taches_vm.dart';
import 'package:mes_taches/modele/taches.dart';

import 'faux_depot.dart';

void main() {
  group('D2 · TachesViewModel — Chargement et transitions d’états', () {
    test('chargement réussi passe par EtatChargement puis EtatDonnees avec les tâches attendues', () async {
      final completer = Completer<List<Tache>>();
      final depot = FauxDepot()..surLireTaches = () => completer.future;
      final vm = TachesViewModel(depot: depot, maxReessais: 0);

      final etatsObserves = <EtatTaches>[];
      vm.addListener(() => etatsObserves.add(vm.etat));

      final futur = vm.charger();
      expect(vm.etat, isA<EtatChargement>());

      final donnees = creerTachesReference();
      completer.complete(donnees);
      await futur;

      expect(etatsObserves, [
        const EtatChargement(tentative: 1, maxTentatives: 1),
        EtatDonnees(donnees),
      ]);
      expect(vm.taches, hasLength(6));
      expect(vm.nombreAFaire, 5);
      expect(vm.bilanTaches, (faites: 1, total: 6));
    });

    test(
      'chargement d’une collection vide passe par EtatChargement puis EtatVide',
      () async {
        final depot = FauxDepot(initiales: const []);
        final vm = TachesViewModel(depot: depot, maxReessais: 0);

        final etatsObserves = <EtatTaches>[];
        vm.addListener(() => etatsObserves.add(vm.etat));

        await vm.charger();

        expect(etatsObserves, [
          const EtatChargement(tentative: 1, maxTentatives: 1),
          const EtatVide(),
        ]);
        expect(vm.taches, isEmpty);
        expect(vm.nombreAFaire, 0);
      },
    );

    test('chargement en échec passe par EtatChargement puis EtatErreur avec un message lisible', () async {
      final depot = FauxDepot()
        ..erreurLecture = const ErreurTransport('Connexion refusée');
      final vm = TachesViewModel(depot: depot, maxReessais: 0);

      final etatsObserves = <EtatTaches>[];
      vm.addListener(() => etatsObserves.add(vm.etat));

      await vm.charger();

      expect(etatsObserves, hasLength(2));
      expect(etatsObserves.first, isA<EtatChargement>());
      expect(
        etatsObserves.last,
        isA<EtatErreur>().having(
          (e) => e.message,
          'message',
          contains('injoignable'),
        ),
      );
    });
  });

  group('D2 · TachesViewModel — Coche, création et suppression confirmées / refusées', () {
    test('coche confirmée (C2) n’altère l’état qu’après confirmation du dépôt et empêche un double appel concurrent', () async {
      final depot = FauxDepot();
      final vm = TachesViewModel(depot: depot, maxReessais: 0);
      await vm.charger();

      final completer = Completer<Tache>();
      depot.surRemplacerTache = (_) => completer.future;

      // Lancer la coche sur t2 (initialement non faite)
      final futur1 = vm.basculerTache('t2');
      expect(vm.operationEnCours('t2'), isTrue);
      // En mode confirmé (C2), la tâche n'a pas encore changé avant la réponse
      expect(vm.tacheParId('t2')!.faite, isFalse);

      // Un second appel concurrent sur t2 est ignoré
      final futur2 = vm.basculerTache('t2');
      expect(await futur2, isNull);
      expect(depot.appelsRemplacement, 1);

      // Le service confirme la modification
      final confirmee = vm.tacheParId('t2')!.copierAvec(faite: true);
      completer.complete(confirmee);
      expect(await futur1, isNull);

      expect(vm.operationEnCours('t2'), isFalse);
      expect(vm.tacheParId('t2')!.faite, isTrue);
      expect(vm.nombreAFaire, 4);
    });

    test('coche refusée ou en panne (C2) laisse l’état inchangé et renvoie le message d’erreur', () async {
      final depot = FauxDepot();
      final vm = TachesViewModel(depot: depot, maxReessais: 0);
      await vm.charger();

      depot.erreurRemplacement = const ErreurPanneServeur(
        500,
        'panne simulée du serveur',
      );

      final avant = List<Tache>.from(vm.taches);
      final erreur = await vm.basculerTache('t2');

      expect(erreur, allOf(contains('500'), contains('panne simulée')));
      expect(vm.taches, equals(avant));
      expect(vm.tacheParId('t2')!.faite, isFalse);
      expect(vm.nombreAFaire, 5);
    });

    test('création confirmée (C1) ajoute la tâche avec l’identifiant attribué par le dépôt ; un refus laisse la liste intacte', () async {
      final depot = FauxDepot();
      final vm = TachesViewModel(depot: depot, maxReessais: 0);
      await vm.charger();

      final erreurOk = await vm.creerTache(
        titre: 'Nouvelle tâche REST',
        priorite: Priorite.haute,
      );
      expect(erreurOk, isNull);
      expect(vm.taches, hasLength(7));
      expect(vm.taches.last.id, 't7');
      expect(vm.taches.last.titre, 'Nouvelle tâche REST');
      expect(vm.nombreAFaire, 6);

      // Cas de refus 400
      depot.erreurCreation = const ErreurRefus(
        400,
        '« title » : ne doit pas être vide',
      );
      final erreurRefus = await vm.creerTache(titre: 'Refusée');
      expect(erreurRefus, contains('ne doit pas être vide'));
      expect(vm.taches, hasLength(7));
    });

    test('suppression confirmée (C3) retire la tâche (et passe à EtatVide si dernière) ; un échec la laisse en place', () async {
      final tUnique = Tache(id: 't1', titre: 'Seule tâche', faite: false);
      final depot = FauxDepot(initiales: [tUnique]);
      final vm = TachesViewModel(depot: depot, maxReessais: 0);
      await vm.charger();

      // Échec 404 ou 500 : la tâche reste présente
      depot.erreurSuppression = const ErreurPanneServeur(500, 'panne');
      final erreur = await vm.supprimerTache('t1');
      expect(erreur, contains('500'));
      expect(vm.taches, [tUnique]);

      // Succès 204 : la tâche est retirée et l'état bascule sur EtatVide
      depot.erreurSuppression = null;
      expect(await vm.supprimerTache('t1'), isNull);
      expect(vm.etat, const EtatVide());
      expect(vm.taches, isEmpty);
    });
  });

  group(
    'Bonus E1 · Réessayer automatiquement les lectures avec délai croissant',
    () {
      test('réessaie au plus 3 fois avec des délais doublés (sans attente réelle) sur ErreurTransport ou ErreurPanneServeur', () async {
        final delaisInjectes = <Duration>[];
        final depot = FauxDepot()
          ..erreurLecture = const ErreurPanneServeur(500, 'panne temporaire');

        final vm = TachesViewModel(
          depot: depot,
          maxReessais: 3,
          delaiInitialReessai: const Duration(milliseconds: 500),
          attendre: (d) async => delaisInjectes.add(d),
        );

        final etatsObserves = <EtatTaches>[];
        vm.addListener(() => etatsObserves.add(vm.etat));

        await vm.charger();

        // 1 essai initial + 3 réessais = 4 appels au dépôt
        expect(depot.appelsLecture, 4);
        // Délais exponentiels : 500 ms, 1000 ms, 2000 ms
        expect(delaisInjectes, [
          const Duration(milliseconds: 500),
          const Duration(milliseconds: 1000),
          const Duration(milliseconds: 2000),
        ]);
        expect(etatsObserves, [
          const EtatChargement(tentative: 1, maxTentatives: 4),
          const EtatChargement(tentative: 2, maxTentatives: 4),
          const EtatChargement(tentative: 3, maxTentatives: 4),
          const EtatChargement(tentative: 4, maxTentatives: 4),
          isA<EtatErreur>(),
        ]);
      });

      test(
        's’arrête dès qu’un réessai réussit et passe en EtatDonnees',
        () async {
          final delaisInjectes = <Duration>[];
          var tentative = 0;
          final depot = FauxDepot()
            ..surLireTaches = () async {
              tentative++;
              if (tentative < 3) {
                throw const ErreurTransport('Coupure réseau passagère');
              }
              return creerTachesReference();
            };

          final vm = TachesViewModel(
            depot: depot,
            maxReessais: 3,
            delaiInitialReessai: const Duration(milliseconds: 400),
            attendre: (d) async => delaisInjectes.add(d),
          );

          await vm.charger();

          expect(depot.appelsLecture, 3);
          expect(delaisInjectes, [
            const Duration(milliseconds: 400),
            const Duration(milliseconds: 800),
          ]);
          expect(vm.etat, isA<EtatDonnees>());
        },
      );

      test(
        'ne réessaie jamais après un refus 4xx ni après une réponse illisible',
        () async {
          final delaisInjectes = <Duration>[];
          final depot = FauxDepot()
            ..erreurLecture = const ErreurReponseIllisible('JSON tronqué');

          final vm = TachesViewModel(
            depot: depot,
            maxReessais: 3,
            attendre: (d) async => delaisInjectes.add(d),
          );

          await vm.charger();
          expect(depot.appelsLecture, 1);
          expect(delaisInjectes, isEmpty);
          expect(vm.etat, isA<EtatErreur>());

          depot.appelsLecture = 0;
          depot.erreurLecture = const ErreurRefus(404, 'ressource inconnue');
          await vm.charger();
          expect(depot.appelsLecture, 1);
          expect(delaisInjectes, isEmpty);
        },
      );
    },
  );

  group('Bonus E2 · Mise à jour optimiste avec retour arrière', () {
    test('coche optimiste met à jour immédiatement avant la réponse, puis restaure l’état précédent en cas d’échec', () async {
      final depot = FauxDepot();
      final vm = TachesViewModel(
        depot: depot,
        maxReessais: 0,
        modeOptimiste: true,
      );
      await vm.charger();

      final completer = Completer<Tache>();
      depot.surRemplacerTache = (_) => completer.future;

      // Lancer la coche sur t2 (initialement non faite)
      final futur = vm.basculerTache('t2');

      // Mise à jour immédiate AVANT la réponse du dépôt
      expect(vm.tacheParId('t2')!.faite, isTrue);
      expect(vm.nombreAFaire, 4);

      // Simuler un échec du service
      completer.completeError(const ErreurPanneServeur(500, 'panne simulée'));
      final message = await futur;

      // Retour arrière automatique vers l'état précédent
      expect(vm.tacheParId('t2')!.faite, isFalse);
      expect(vm.nombreAFaire, 5);
      expect(message, allOf(contains('restauré'), contains('500')));
    });
  });

  group('Bonus E3 · Modifier une tâche (PUT)', () {
    test('modifierTache remplace la tâche après confirmation du dépôt et conserve l’ancienne en cas d’échec', () async {
      final depot = FauxDepot();
      final vm = TachesViewModel(depot: depot, maxReessais: 0);
      await vm.charger();

      final originale = vm.tacheParId('t2')!;
      final modifiee = originale.copierAvec(
        titre: 'Relire le CM 01 et le CM 02',
        priorite: Priorite.haute,
      );

      expect(await vm.modifierTache(modifiee), isNull);
      expect(vm.tacheParId('t2'), equals(modifiee));

      // Échec sur modification suivante : l'état reste à `modifiee`
      depot.erreurRemplacement = const ErreurRefus(400, 'titre invalide');
      final tentativeInvalide = modifiee.copierAvec(titre: 'Autre');
      final erreur = await vm.modifierTache(tentativeInvalide);

      expect(erreur, contains('titre invalide'));
      expect(vm.tacheParId('t2'), equals(modifiee));
    });
  });
}

# PortPilot

Petit outil open source pour inspecter les ports TCP en écoute sur son propre PC Windows, repérer le processus propriétaire et proposer de le stopper avec confirmation.

## Plan du MVP

1. Scanner les ports TCP locaux en écoute.
2. Afficher l'adresse, le port, le PID, le nom et le chemin de l'exécutable.
3. Tenter d'indiquer le dossier du projet à partir des chemins présents dans la ligne de commande. Cette association est indicative : Windows ne fournit pas toujours le dossier de travail du processus.
4. Permettre l'arrêt d'un processus uniquement après revalidation du propriétaire et saisie de `STOP`.
5. Documenter les limites et vérifier les cas essentiels avec des tests autonomes.

## Prérequis

- Windows 10 ou 11
- Windows PowerShell 5.1 ou PowerShell 7+
- Pour arrêter certains processus, ouvrir PowerShell en tant qu'administrateur

L'inspection est locale et ne nécessite pas de privilèges administrateur dans la plupart des cas. PortPilot ne scanne pas de machines distantes, ne modifie pas le pare-feu et ne tue aucun processus automatiquement.

## Utilisation

Depuis ce dossier :

```powershell
.\PortPilot.ps1
.\PortPilot.ps1 -Port 3000
.\PortPilot.ps1 -Port 3000 -Stop
.\PortPilot.ps1 -Port 3000 -Json
.\PortPilot.ps1 -Port 3000 -Stop -WhatIf
```

Sans `-Port`, la commande liste tous les ports TCP en écoute. Avec `-Stop`, PortPilot affiche d'abord le processus, vérifie qu'il est toujours le propriétaire, puis demande de saisir exactement `STOP`. Les PID système (0 à 4) et le processus PortPilot lui-même sont protégés. `-WhatIf` montre l'action prévue sans arrêter le processus.

Un refus d'accès est affiché explicitement. Dans ce cas, relancer le terminal avec les droits nécessaires, après avoir vérifié le processus concerné.

## Limites connues

- La première version couvre TCP; une socket UDP n'a pas le même état « en écoute ».
- Le chemin du projet est une déduction à partir des chemins absolus de la ligne de commande. Pour certains processus, aucun projet ne pourra être déterminé.
- PortPilot arrête le processus, pas le port indépendamment de celui-ci. Une application ou un gestionnaire de services peut le relancer.
- Le scan repose sur le module Windows `NetTCPIP`.

## Tests

```powershell
.\tests\Run-Tests.ps1
```

Les tests ne nécessitent pas de module tiers. La CI GitHub exécute les tests sous Windows PowerShell 5.1 et PowerShell 7.

## Licence

MIT. Voir [LICENSE](./LICENSE).

## Préparer une publication GitHub

PortPilot est préparé pour une première version `v0.1.0`. Pour le publier toi-même :

1. Crée un dépôt GitHub public nommé `PortPilot`, sans générer de README ni de licence.
2. Depuis ce dossier, ajoute le dépôt distant et envoie la branche et le tag locaux :

   ```powershell
   git remote add origin https://github.com/<ton-compte>/PortPilot.git
   git push -u origin main
   git push origin v0.1.0
   ```

3. Crée une Release GitHub à partir du tag `v0.1.0` et joins `dist/PortPilot-v0.1.0.zip` ainsi que son fichier `.sha256`.

Le ZIP est une version portable : il n'y a pas d'installateur ni de dépendance à télécharger.

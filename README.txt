LeNoobInconnu OS 10 - version OpenComputers
============================================

Installation
------------
1. Copiez le dossier LeNoobInconnuOS dans /home/LeNoobInconnuOS.
2. Depuis le shell OpenComputers, lancez :
   lua /home/LeNoobInconnuOS/main.lua
3. Connexion de demonstration : Administrateur / admin.

Le premier lancement cree les dossiers utilisateur et les fichiers de demonstration.
Les fichiers existants ne sont pas ecrases.

Modules
-------
system/config.lua : configuration persistante via serialization.
system/gui.lua    : API lniGUI et rendu des fenetres, bureau et barre des taches.
system/apps.lua   : applications integrees et gestion des entrees.
main.lua          : demarrage, connexion, evenements et gestion des fenetres.

Fonctions lniGUI exposees par system.gui
-----------------------------------------
GUI:createWindow(title, x, y, width, height, app, state)
GUI:createButton(x, y, width, label, selected)
GUI:createMenu(x, y, width, items, selected)
GUI:createTaskbar(config)
GUI:createDesktop(config)
GUI:createDialog(message, buttons)

Les quatre raccourcis epingles de la barre des taches ouvrent Explorateur, Terminal,
Bloc-notes et Calculatrice. Le volume est une preference d'interface ; il ne controle
pas l'audio du materiel.

Commandes du gestionnaire de fichiers
-------------------------------------
Entree ouvre le dossier/fichier selectionne, Backspace revient au dossier parent.
n cree un dossier, f cree un fichier, c copie, x coupe, v colle, r renomme,
d deplace l'entree selectionnee dans la corbeille. Les fichiers texte sont ouverts
dans le bloc-notes.

Terminal
--------
Commandes incluses : help, ls, pwd, cd, cat, echo, mkdir, touch, rm, clear.
Le terminal est volontairement limite a ces commandes et ne transmet pas les entrees
a un shell arbitraire.

Limites materielles et securite
-------------------------------
Il s'agit d'une interface de demonstration pour OpenComputers, pas d'un remplacement
de Windows. Snake, Demineur et Paint sont des demos simplifiees ; le navigateur et
le lecteur audio ne telechargent ni ne decodent de contenu, et le visualiseur affiche
un fichier de demonstration texte. L'interface reseau indique seulement la presence
d'un modem. L'utilisation CPU detaillee et les comptes securises ne sont pas fournis.
Le mot de passe admin par defaut est stocke dans /home/LeNoobInconnu/config/settings.cfg
et n'est pas une protection de securite. Changez-le avant tout usage partage.

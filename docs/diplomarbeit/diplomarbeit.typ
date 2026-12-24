#set page(paper: "a4", margin: (left: 3cm, right: 2.5cm, y: 2.5cm))
#set text(font: ("Times New Roman", "Liberation Serif"), size: 12pt, lang: "en",
          top-edge: "ascender", bottom-edge: "descender")
#set par(justify: true, leading: 0.62em)   // 0.62em = line spacing 1.5
#show heading.where(level: 1): it => { pagebreak(weak: true); it }


// TITLE
#align(center)[
  #text(size: 14pt, weight: "bold")[HTL BULME Graz-Gösting] \
  Tageskolleg Informatik

  #v(5cm)

  DIPLOMA THESIS

  #v(0.5cm)
  #text(size: 26pt, weight: "bold")[VoBi-Tour]

  #v(0.3cm)
  #text(size: 15pt)[Constraint-Based Dynamic Tour Optimization \ for Delivery and Disposal Operations]

  #v(1fr)

  #grid(columns: 2, column-gutter: 1.5cm, row-gutter: 0.5cm, align: left,
    [Authors:],     [Gabriel Binderbauer, 3/4AKIFT \ Mario Vogrin, 3/4AKIFT],
    [Supervisor:],  [Simon Gunacker],
    [School year:], [2026/27],
  )

  #v(2cm)
  Graz, Date TODO
]


// FRONT MATTER: roman page numbers, headings without chapter number
#set page(numbering: "i")

#[
#set text(lang: "de")   // German hyphenation

= Eidesstattliche Erklärung
 
Ich erkläre an Eides statt, dass ich die vorliegende Diplomarbeit bzw. den mir
zugeordneten Teil selbstständig verfasst habe. Ich habe keine anderen als die
angegebenen Quellen und Hilfsmittel verwendet. Alle Stellen, die wörtlich oder
sinngemäß aus Quellen übernommen wurden, sind als solche gekennzeichnet.
 
Werkzeuge der künstlichen Intelligenz habe ich nur in dem Umfang eingesetzt, der
im Begleitprotokoll angegeben ist (Programm und Verwendungszweck).
 
Die Arbeit wurde in dieser oder ähnlicher Form weder im In- noch im Ausland als
Prüfungsarbeit vorgelegt.

#v(1.5cm)
Graz, am #box(width: 4cm, repeat[.])

#v(2cm)
#grid(columns: (1fr, 1fr), column-gutter: 1.5cm,
  [#line(length: 100%, stroke: 0.5pt) Gabriel Binderbauer],
  [#line(length: 100%, stroke: 0.5pt) Mario Vogrin],
)
]

= Abstract

Transportation, Disposal or Delivery-Services plan their Routes mostly on experience, wich allows for the possibility of unnecessary detours, wich raise the costs of the company involved and takes more time than necessary. Often bridges who are too low or streets that are narrow can get in the way and change quickly because of newer constructions. 
This diploma thesis develops an application for desktop or mobile devices called VoBi-Tour. It creates a route for drivers by scanning delivery notes. The scanned data gets fed into an algorithm and drawn on a map on the clients devices.

The client is built with Qt/QML and C++. A server calculates the routes using PostgreSQL with PostGIS and pgRouting on OpenStreetMap data. Street restrictions like height, width or weight are also read via OpenStreetMap and considered by the algorithm by giving each street a respective value. Addresses are matched to the nearest road segment, including the side of the street.The stops order is optimized by a cost matrix of the filtered road network. Drivers are also able to add stops and comments for future tours and are able to drive old tours again without having to recalculate.

// TODO: Kurzfassung (deutscher Abstract), am Ende Pflicht
// = Kurzfassung


// TABLE OF CONTENTS
#outline(title: "Table of Contents")


// CHAPTERS: arabic page numbers starting at 1, numbered headings
#set page(numbering: "1")
#counter(page).update(1)
#set heading(numbering: "1.1")

= Introduction
// Mario und Gabriel, 1/2 bis 1 Seite

== Problem
// TODO:
// - Touren werden oft nach Erfahrung geplant, dadurch entstehen Umwege
// - Zu niedrige Brücken, schmale Straßen und Gewichtsgrenzen werden leicht übersehen
// - Für "mostly on experience" eine Quelle suchen oder als eigene Annahme kennzeichnen

== Objective
// TODO:
// - App berechnet die Reihenfolge der Stopps und beachtet Höhe, Breite, Gewicht
// - Einsatz: Lieferung und Entsorgung. Eine ganze Straße besteht aus vielen Stopps

== Research Question
// TODO:
// - Wie viel Fahrzeit und Strecke spart VoBi-Tour gegenüber einer von Menschen geplanten Route?
// - Nutzen: weniger Arbeitszeit, weniger CO2 (Quelle für den Faktor nötig)
// - Optimiert wird nach Fahrzeit, die Strecke wird mitgemessen
// - Messung: gleiche Stopps, gleicher Start, gleiches Fahrzeug, gleiche Kostenmatrix

== Scope and Limitations
// TODO:
// - Live-Verkehr nur für die Anzeige, nicht für die Berechnung
// - Version 1: Disponenten-Ansicht ist auch für den Fahrer sichtbar
// - Fehlen Werte in OpenStreetMap, gilt die Straße als befahrbar, mit Warnung

== Division of Work
// TODO:
// - Mario: Backend und Datenbank. Gabriel: Frontend mit Qt/QML


= Requirements
// Mario, 1/2 Seite

== Client
// TODO:
// - Karte mit Route und Stopps anzeigen
// - GPS-Position verwenden
// - Offline weiterarbeiten und später synchronisieren
// - Am Handy/Tablet und am Desktop laufen

== Server and Database
// TODO:
// - Tourdaten mit Beziehungen speichern (Tour, Stopp, Fahrer, Fahrzeug)
// - Punkte, Linien und Flächen speichern
// - Wege im echten Straßennetz mit Einbahnen berechnen
// - Straßen nach Höhe, Breite und Gewicht filtern
// - Frei nutzbare Software


= System Architecture
// Mario, 1 Seite mit Diagramm. Im Text mit @fig-architecture verweisen

#figure(
  image("docs/architecture/Client-Server.png", width: 100%),
  caption: [Client-server architecture of VoBi-Tour],
) <fig-architecture>

// TODO:
// - Client: Qt/QML und C++, SQLite als lokaler Speicher
// - Server: Python mit REST-API, OR-Tools für die Reihenfolge
// - Datenbank: PostgreSQL mit PostGIS (Geometrie) und pgRouting (Wege, Kostenmatrix)
// - Verbindung: HTTP mit JSON
// - Externe Daten: OpenStreetMap (Straßen, Adressen), TomTom (Verkehr)
// - Ablauf: OSM-Import, Adressen zuordnen, Kostenmatrix, Reihenfolge mit OR-Tools, Karte
// - Stand: Datenmodell, Import, Zuordnung fertig. Parser in Arbeit. Matrix, Reihenfolge geplant
// - Serverstandort: Mini-PC im Fahrzeug oder Server in der Firma


= Technical Evaluation


Before development started, two frameworks were taken into consideration for this project. Ionics with Vue and Qt with C++. The frameworks got tested through a small prototype of the app. Both Frameworks had the same task: Show a map of Graz and colour the roads according to the current traffic situation. With this method the frameworks could be evaluated by their complexity
and by how well they fit the planned architecture and existing coding-knowledge of the team.

== Ionic
_Written by: Mario Vogrin_

Ionic is a UI framework for building apps for iOS, Android and the web with web technologies.
 
The prototype was created as an Ionic Vue project. The map was implemented with Leaflet, an open-source JavaScript library for interactive maps @leaflet. 

The map was centred on Graz and every time the user moved the map, the coordinates of the visible area (south-west and north-east corner) were read through the
`moveend` event. 

The Overpass API, a read-only interface for querying selected parts of the OpenStreetMap data @overpass, was used to load the positions of every single bus stop in the visible area.
Traffic data came from the TomTom Flow Segment Data service, which returns speed and travel times of the road section closest to a given coordinate @tomtom_flow. Because the service only accepts single points, a set of fixed coordinates (points) around the school was created. The line that went through these points was coloured according to the traffic situation (green: light traffic, yellow: standard, red: high traffic)

First comment and description by the developer: "Installing and importing OpenStreetMap was pretty easy. Fetching the tiles works fine too, just set the coordinates and zoom level, and then fetch them from OpenStreetMap via a basic HTTPS request.

But then I hit a snag: the container was so small at the start that my tiles ended up completely misaligned or tiny. There are a few ways to fix this known issue with Ionic and OpenStreetMap. One solution is to import a function that triggers a map resize whenever the div container resizes. For now, I chose to just use a timer so the tiles are fetched only after Ionic finishes building the page. Making this work requires quite a few built-in Vue and Ionic functions."
 
The framework ran into some issues after the first steps because there is no API for Graz that provides delay data. We could only fetch all bus/tram stop locations from the OpenStreetMap / Overpass API and place markers for them. It would have to simulate delays using a random function, which unfortunately won't work in a live environment.

The conclusion: Ionic is a powerful tool and could have been a great framework for our endeavor. Problems were a very difficult setup and major problems that took the team way too long for a short prototype.

// TODO: Screenshot aus Issue #2, Versionen von Ionic, Vue und Leaflet
// #figure(image("docs/pics/ionic.png", width: 60%), caption: [...]) <fig-ionic>

== Qt
_Written by: Gabriel Binderbauer_

Qt is a cross-platform framework for #box[C++]. Its user interface technology "Qt Quick" is used with the declarative language QML. 
Qt provides desktop and mobile applications. It also allows working with C++ through the Qt Quick module and a C++ API @qt_quick.

The prototype has exactly that separation between the interface via QML and C++ logic. It started with implementig the `QQmlApplicationEngine` which loads the main QML file. The map was created through MapView inside the Qt Location module. That made implementing pretty easy early on. TomTom was also used for Qt. With the `QAbstractListModel` traffic could be managed by monitoring set points on the map. Those were Neutorgasse, Herrengasse and Jakominiplatz. For each point, a request got send by the model to TomTom Flow @tomtom_flow with a `QNetworkAccessManager`. The JSON response showed the current traffic-speed and evaluated numerically the assigned colours for that speed. 
In QML a `MapItemView` drew a line for each entry.

```qml
line.color: speedRatio > 0.8 ? "green"
          : (speedRatio > 0.5 ? "yellow" : "red")
```

A timer refreshes the traffic-speed calculations for every 60 seconds.With a `TapHandler`, the user can
tap on the map to add a new point, whose road section is then loaded as well. 



// TODO: Screenshot aus Issue #2, Qt-Version
// #figure(image("docs/pics/qt.png", width: 60%), caption: [...]) <fig-qt>

== Comparison and Decision
_Written by Gabriel Binderbauer_

The team decided to use Qt and C++ for the project after some discussion. The reasons are:

*Map integration:*
In Qt map is easily available via 'MapView'. Ionics needed some extra workaround and seemed more time consuming to the team.

*Existing knowledge:*
The team has more experience in C++ than in JavaScript which would have been the choice for Ionic. C++ is already known by the developer team and therefore the better choice for professional programming.

*Performance:*
As a compiled language, #box[C++] is generally
faster than JavaScript for computation-heavy tasks. A published report of the ACCU, shows differences between 1.2 to 6 times better performance in favour of #box[C++] @accu_nodecpp.
  
Doing the benchmarking ourselves proofed difficult for the team, because a scientific comparison was not possible at this time with different testing-machines and time management.
By doing some research we found out that C++ is the better choice for rendering maps and processing Data

*Desktop and mobile from one code base:* 
The VoBi-Tour application targets dispatchers mostly at a desktop and drivers on a phone. Qt supports both natively already.


= Database Decision
// Mario, 1 Seite mit Tabelle

== PostgreSQL with PostGIS and pgRouting
// TODO: gewählt. Quelle: @pgrouting_costmatrix
// - Tourdaten, Geometrie und Straßennetz in einem System
// - pgRouting rechnet mit Einbahnen
// - Fahrzeugmaße und Korrekturen der Fahrer kommen direkt in die Abfrage
// - Nachteil: läuft nicht einfach am Handy, deshalb Server plus SQLite

== MongoDB
// TODO: nicht gewählt. Quelle: @mongodb_graphlookup
// - Kann Umkreissuche, Doku zu $graphLookup nennt weder Gewichte noch kürzeste Wege

== Neo4j
// TODO: nicht gewählt, stärkste Alternative. Quellen: @neo4j_gds, @neo4j_spatial
// - Kann kürzeste Wege mit Gewichten berechnen und filtern
// - Der Graph muss extra in den Speicher geladen werden
// - Doku nennt als Geometrie nur Punkte, wir brauchen auch Linien und Flächen

== SQLite
// TODO: nur am Client. Quellen: @sqlite_whentouse, @qt_sql
// - Gut als lokaler Speicher, für viele Netzzugriffe empfiehlt die Doku eine Server-Datenbank


= Data Model
// Mario, 1 Seite. Volles ERD im Anhang: @fig-erd
// TODO: vereinfachtes ERD (nur Tabellen und Beziehungen) erstellen und hier einfügen
// - Das ERD zeigt die Server-Datenbank
// - Vier Gruppen: Stammdaten, Tagesbetrieb, Routing, OpenStreetMap-Import
// - Eine Tour hat viele Stopps, jeder Stopp gehört zu einer Adresse
// - Eigene Tabellen verweisen auf OSM-IDs, nicht auf gid (ändert sich bei jedem Import)
// - street_attribute wird neu gefüllt, street_override behält die Korrekturen


// REFERENCES
#bibliography("references.bib", title: "References", style: "ieee")


// APPENDIX
#counter(heading).update(0)
#set heading(numbering: "A.1", supplement: [Appendix])

= Begleitprotokoll

#table(
  columns: (2.3cm, 2.5cm, 1fr, 1fr),
  align: left,
  stroke: 0.5pt,
  inset: 6pt,
  table.header([*Date*], [*Author*], [*Activity*], [*Tools and aids (incl. AI)*]),
  ..range(12 * 4).map(_ => [~]),   // durch echte Einträge ersetzen
)

// A3, weil das ERD auf A4 nicht lesbar ist
#set page(paper: "a3", margin: (x: 2cm, y: 2cm))

= Entity-Relationship Diagram

#figure(
  image("docs/database/erd.png", height: 35cm),
  caption: [Entity-relationship diagram of the server database],
) <fig-erd>

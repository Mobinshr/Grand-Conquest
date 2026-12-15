# Historical map data sources

## CShapes 2.0

Grand Conquest uses the CShapes 2.0 historical boundary dataset to obtain country polygons and capital coordinates valid on the scenario date **1 September 1939**.

- Dataset publisher: International Conflict Research group, ETH Zürich.
- Dataset page: https://icr.ethz.ch/data/cshapes/
- Citation: Schvitz, Guy, Seraina Rüegger, Luc Girardin, Lars-Erik Cederman, Nils Weidmann, and Kristian Skrede Gleditsch (2022), “Mapping The International System, 1886-2017: The CShapes 2.0 Dataset,” Journal of Conflict Resolution, 66(1), 144–161.
- Dataset license: **Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International (CC BY-NC-SA 4.0)**.
- The build script queries a public CShapes 2.0 ArcGIS feature layer for features whose validity interval contains the requested date, then simplifies the geometry for mobile rendering.
- The generated country geometry uses an equirectangular 2:1 projection (1000×500 map units), with antimeridian-crossing shapes split at both map edges. Starting armies, fleets, aircraft and operational areas use the same coordinate system.

The CShapes dataset license applies to the downloaded and derived boundary data included in the game build. The game's own source code remains under the MIT license. The MIT code license does not relicense the CShapes data.

**Non-commercial restriction:** CShapes 2.0 is licensed for non-commercial use. A commercial release or monetized distribution of a build containing this data requires separate permission or a replacement map dataset with suitable commercial rights.

## Scope and historical caveats

CShapes records historical state and dependent-territory boundaries over time. The map is selected for 1 September 1939; it is not a map of post-war borders.

The map polygons are national/state boundary data, not a province-level military map. The seven Germany–Poland operational sectors and the six starting army counters are gameplay prototypes, not a verified historical order of battle or official administrative subdivision dataset.

## Wikimedia reference map

The July 1939 public-domain map by Aronnax1993 on Wikimedia Commons was consulted as a visual reference only; it is not embedded in the game.

https://commons.wikimedia.org/wiki/File:Jul_1939.PNG

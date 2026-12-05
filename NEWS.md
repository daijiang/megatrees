# megatrees 1.0.4

* Rebuilt the root information (`genus_family_root`) of the plant mega-trees
  `tree_plant_otl`, `tree_plant_Carruthers` and the 100 trees of
  `get_tree_plant_n100_Carruthers()` with rtrees 2.1.0. The trees themselves
  are unchanged.
  * Intergeneric hybrids written `X_Nothogenus_epithet` now belong to their
    nothogenus. In `tree_plant_otl`, the 14 such tips (Apiaceae, Rosaceae,
    Poaceae, orchids, ...) formed a genus "X" placed in Orchidaceae, whose
    basal node was near the angiosperm root (135.8 Ma); so was the
    Orchidaceae basal node, now at 66.5 Ma.
  * A few stray tips (homonyms, misclassified or misplaced tips) are left out
    of a family's basal node, which they made far too old: 17 tips in 12
    families of `tree_plant_otl` (e.g. Rosaceae from 123.7 to 94.6 Ma,
    Amaranthaceae from 123.7 to 43.7 Ma) and 32 tips in 23 families of
    `tree_plant_Carruthers` (e.g. Aquifoliaceae from 144.4 to 17.3 Ma). They
    are listed in `attr(tree$genus_family_root, "stray_tips")`.
* The cached copy of `tree_plant_n100_Carruthers.rda` is refreshed
  automatically on the next call of `get_tree_plant_n100_Carruthers()`.

# megatrees 1.0.3

* `tree_plant_Carruthers` and `get_tree_plant_n100_Carruthers()` updated to
  the 2026-09-30 release of Carruthers et al. (2026). The best tree has
  117,924 species tips, the same species as each of the 100 trees, which are
  thus its uncertainty set.
* Cite the published paper: Carruthers et al. (2026), Applications in Plant
  Sciences, <doi:10.1002/aps3.70092>.
* The large data sets downloaded from GitHub are downloaded again when the
  copy on GitHub is newer than the cached one.

# megatrees 1.0.2

* Updated `tree_plant_Carruthers` to a newer best tree of Carruthers et al.

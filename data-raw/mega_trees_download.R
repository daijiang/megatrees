library(tidyverse)
library(ape)

# plant Smith & Brown 2018 ----
load(rawConnection(RCurl::getBinaryURL("https://raw.githubusercontent.com/jinyizju/V.PhyloMaker/master/data/GBOTB.extended.rda")))

## Root information (genus_family_root) of the plant trees needs rtrees >= 2.1.0
## (about 1 s per tree), which
## - reads intergeneric hybrids "X_Beruladium_procurrens" as nothogenus
##   Beruladium. Before, the 14 "X_" tips of GBOTB.extended (Apiaceae, Rosaceae,
##   Poaceae, orchids, ...) formed a genus "X", placed in Orchidaceae, whose basal
##   node was near the angiosperm root (135.8 Ma) -- and so was Orchidaceae's.
## - leaves a few stray tips (homonyms, misclassified or misplaced tips) out of a
##   family's basal node: e.g. Nuttallia_rhizomata (a Loasaceae homonym) had put
##   the Rosaceae basal node at Pentapetalae (123.7 Ma, now 94.6 Ma); 17 tips in
##   12 families. See attr(tree_plant_otl$genus_family_root, "stray_tips").
## The tree itself is unchanged: GBOTB.extended + add_root_info() reproduces
## tree_plant_otl exactly.
tree_plant_otl = rtrees::add_root_info(tree = GBOTB.extended, classification = dplyr::filter(rtrees::classifications, taxon == "plant"))
usethis::use_data(tree_plant_otl, overwrite = T, compress = "xz")
tools::checkRdaFiles("data/tree_plant_otl.rda")

# plant Carruthers et al. 2026
## https://doi.org/10.1002/aps3.70092
## https://osf.io/9tbha/overview
xfun::pkg_attach2(c("osfr"))
project = osfr::osf_retrieve_node("9tbha")
tree_files = osfr::osf_ls_files(project, n_max = Inf)
tree_files_to_use = c("best_wcvp.tre_dated", "zipped-dated-wcvp-trees.zip")
tree_files_to_use = dplyr::filter(tree_files, name %in% tree_files_to_use)
temp_dir = "~/Documents" # "/var/folders/xb/rf6kx0sn5vl3jxtrxfyl4h3jng1rtb/T//RtmpYaHsVZ"
tree_d = osfr::osf_download(tree_files_to_use, temp_dir, conflicts = "overwrite")
pt_1 = ape::read.tree(filter(tree_d, name == "best_wcvp.tre_dated")$local_path)
## The 2026-09-30 best tree has one placeholder tip, "NA_NA_NA" (no taxon at all),
## which the strict parser below would reject; drop it first.
pt_1 = ape::drop.tip(pt_1, which(pt_1$tip.label == "NA_NA_NA"))
## Tip labels are Order_Family_Genus_species. Parse strictly: a label with too
## few parts should error, not silently yield a garbage genus (str_remove() is
## a no-op once the label runs out of underscores). The bootstrap trees (unlike
## best_wcvp.tre_dated) also carry 39 tips with MORE than 4 parts -- infraspecific
## ranks and nomenclatural notes, e.g. Saxifragales_Crassulaceae_Echeveria_bella_f._major,
## Rosales_Urticaceae_Pilea_pelonae_nom._nud., Rosales_Moraceae_Ficus_variegata_Blume_1825.
## Merge the surplus into `species` so is_binomial flags them and they get dropped.
parse_carruthers_tips = function(tip_label) {
  tibble(tip_label = tip_label) |>
    tidyr::separate_wider_delim(
      tip_label, delim = "_",
      names = c("order", "family", "genus", "species"),
      too_few = "error", too_many = "merge", cols_remove = FALSE
    ) |>
    # order/family are the literal string "NA" for 47 tips, not a real NA
    mutate(across(c(order, family), \(x) na_if(x, "NA")),
           tips = paste(genus, species, sep = "_"),
           is_binomial = str_detect(species, "^[a-z][a-z-]+$"))
}

pt_1_taxon = parse_carruthers_tips(pt_1$tip.label)
n_distinct(pt_1_taxon$tips) # 123,182 ---> 117,933
n_distinct(pt_1_taxon$genus) # 12,684 ---> 12,236
n_distinct(pt_1_taxon$family) # 515 ---> 475
count(pt_1_taxon, is_binomial) # false 9
# saveRDS(pt_1_taxon, "carruthers_taxonomy.rds")

## source-data problems to clean before using the tree
filter(pt_1_taxon, !is_binomial) # 9 tips: Flagellaria_sp., Hypericum_×, Taraxacum_sect., ...
pt_1_taxon$tips[duplicated(pt_1_taxon$tips)] # 1 tip: Tmesipteris_truncata
filter(pt_1_taxon, is.na(family)) # 47 tips with no order/family in the label

## drop by index, not by label, so the duplicate loses only one of its two tips
idx_drop = which(!pt_1_taxon$is_binomial | duplicated(pt_1_taxon$tips))
pt_1 = ape::drop.tip(pt_1, idx_drop)
pt_1_taxon = parse_carruthers_tips(pt_1$tip.label) # re-parse: drop.tip reorders tips
stopifnot(!anyDuplicated(pt_1_taxon$tips), all(pt_1_taxon$is_binomial))
pt_1$tip.label = pt_1_taxon$tips
# 117,924 tips
n_distinct(pt_1$tip.label)

## Compare genus -> family against rtrees, but do NOT append the differences:
## all 12,236 Carruthers genera are already in rtrees::classifications, and the
## ~118 mismatches are family circumscription disagreements (Carruthers lumps
## ferns: Thelypteris -> Aspleniaceae, Dryopteris -> Polypodiaceae; also
## Chenopodium -> Chenopodiaceae, Cordia -> Boraginaceae). Adding them would
## give some genera two families and break the one-row-per-genus invariant.
plt_cls = filter(rtrees::classifications, taxon == "plant")
wcvp_class = distinct(select(pt_1_taxon, genus, family)) |> mutate(taxon = "plant")
count(wcvp_class, genus) |> filter(n > 1) # 50 genera with >1 family in the source labels
setdiff(wcvp_class$genus, plt_cls$genus) # character(0): nothing is actually missing
anti_join(wcvp_class, plt_cls, by = c("genus", "family", "taxon")) # circumscription conflicts only
## rtrees >= 2.1.0: stray tips are left out of family basal nodes. In this tree
## they are misplaced tips (their label family agrees with rtrees::classifications),
## e.g. Ilex_metabaptista put the Aquifoliaceae basal node at 144.4 Ma (now 17.3 Ma);
## 32 tips in 23 families. See attr(pt_1_2$genus_family_root, "stray_tips").
pt_1_2 = rtrees::add_root_info(pt_1, classification = filter(rtrees::classifications, taxon == "plant"))
pt_1_2$genus_family_root |> View()
tree_plant_Carruthers = pt_1_2
usethis::use_data(tree_plant_Carruthers, overwrite = T, compress = "xz")

## NOTE: both OSF files were re-downloaded after the 2026-09-30 update and are now
## the same release. All 100 sampled bootstrap trees and the best tree have exactly
## the same 117,924 binomial tips after cleaning, so tree_plant_n100_Carruthers IS a
## matched uncertainty set for tree_plant_Carruthers. (Before the update the zip was
## from Dec 2025 and the best tree from June 2026: 123,182 vs 117,934 tips, with
## 8,898 species only in the best tree and 14,113 only in the bootstrap trees.)
## Raw tips: 117,934 (best) with 1 placeholder "NA_NA_NA" tip dropped above; the
## bootstrap trees have 117,933 each, 9 of them non-binomial and dropped.
tree_list = unzip(filter(tree_d, name == "zipped-dated-wcvp-trees.zip")$local_path, list = TRUE)$Name
set.seed(1998)
trees_to_proc = sample(tree_list, 100) |> sort()

unzip(filter(tree_d, name == "zipped-dated-wcvp-trees.zip")$local_path, files = trees_to_proc,
      exdir = file.path(temp_dir, "dated-trees"))
all_bt = list.files(file.path(temp_dir, "dated-trees"), full.names = TRUE)
ape::read.tree(all_bt[1])

pt_multi = vector("list", length(all_bt))
names(pt_multi) = basename(all_bt)
for(i in 1:length(all_bt)) {
  ti = ape::read.tree(all_bt[i])
  ti = ape::drop.tip(ti, which(ti$tip.label == "NA_NA_NA"))
  ti_taxon = parse_carruthers_tips(ti$tip.label)
  ti = ape::drop.tip(ti, which(!ti_taxon$is_binomial | duplicated(ti_taxon$tips)))
  ti_taxon = parse_carruthers_tips(ti$tip.label)
  stopifnot(!anyDuplicated(ti_taxon$tips))
  ti$tip.label = ti_taxon$tips
  ti_2 = add_root_info(ti, classification = filter(rtrees::classifications, taxon == "plant"))
  pt_multi[[i]] = ti_2
  cat(i, "out of 100 done\t")
}
class(pt_multi) = "multiPhylo"
saveRDS(pt_multi, "pt_multi.rds")
tree_plant_n100_Carruthers = readRDS("pt_multi.rds")
usethis::use_data(tree_plant_n100_Carruthers, overwrite = T, compress = "xz")
# this file was later manually uploaded to the GitHub repository as a release

## To refresh only the root information of the plant trees (e.g. after a change
## in rtrees::add_root_info() or rtrees::classifications) without downloading the
## source trees again: add_root_info() leaves the tree itself unchanged.
refresh_root_info = function(tr) {
  tr$genus_family_root = NULL
  rtrees::add_root_info(tr, classification = filter(rtrees::classifications, taxon == "plant"))
}
# tree_plant_otl = refresh_root_info(megatrees::tree_plant_otl)
# tree_plant_Carruthers = refresh_root_info(megatrees::tree_plant_Carruthers)
# tree_plant_n100_Carruthers = megatrees::get_tree_plant_n100_Carruthers()
# tree_plant_n100_Carruthers = structure(lapply(tree_plant_n100_Carruthers, refresh_root_info),
#                                        class = "multiPhylo")


# fish tree of life ----plt_cls
# time tree
fishurl = "https://fishtreeoflife.org/downloads/actinopt_12k_treePL.tre.xz"
fishurl = "https://fishtreeoflife.org/downloads/actinopt_12k_treePL.tre.xz"
tempf = tempfile()
download.file(fishurl, tempf)
fish_tree_12k = ape::read.tree(tempf) # 11638 species, no node labels
unlink(tempf)
fish_tree_12k$node.label = paste0("N", 1:Nnode(fish_tree_12k))

ggtree::ggtree(fish_tree_12k, layout = "circular")
# find roots for fish tree
tree_fish_12k = rtrees::add_root_info(fish_tree_12k, dplyr::filter(rtrees::classifications, taxon == "fish"))
usethis::use_data(tree_fish_12k, overwrite = T, compress = "xz")

# fish full tree with missing species inserted as death-birth process ----
fishurl2 = "https://fishtreeoflife.org/downloads/actinopt_full.trees.xz"
tempf = tempfile()
download.file(fishurl2, tempf)
tree_fish_32k_n100 = ape::read.tree(tempf)
unlink(tempf)
str(tree_fish_32k_n100) # 100 phylogenies
tree_fish_32k_n100[[1]] # 31516 species each
Nnode(tree_fish_32k_n100[[1]])
Nnode(tree_fish_32k_n100[[2]])
ggtree::ggtree(tree_fish_32k_n100[[1]], layout = "circular")
# unlink(tempf)
setdiff(unique(str_extract(tree_fish_32k_n100[[1]]$tip.label, "^[^_]+")),
        dplyr::filter(rtrees::classifications, taxon == "fish")$genus)
# take a while
tree_fish_32k_n100 = parallel::mclapply(tree_fish_32k_n100, function(x){
  rtrees::add_root_info(x, dplyr::filter(rtrees::classifications, taxon == "fish"))
}, mc.cores = 50)
tree_fish_32k_n100[[2]]$genus_family_root
class(tree_fish_32k_n100) = c(class(tree_fish_32k_n100), "multiPhylo")

# too large to host megatrees online, reduce to 50 trees?
set.seed(123)
n_keep = sample(x = 1:length(tree_fish_32k_n100), size = 50, replace = FALSE)
tree_fish_32k_n50 = tree_fish_32k_n100[n_keep]
# usethis::use_data(tree_fish_32k_n100, overwrite = T, compress = "xz")
usethis::use_data(tree_fish_32k_n50, overwrite = T, compress = "xz")


# birds vertlife ----
dir.create("bird_trees")
for(i in paste0("https://data.vertlife.org/birdtree/Stage2/",
                c("EricsonStage2_0001_1000.zip", "EricsonStage2_1001_2000.zip",
                  "EricsonStage2_2001_3000.zip", "EricsonStage2_3001_4000.zip",
                  "EricsonStage2_4001_5000.zip", "EricsonStage2_5001_6000.zip",
                  "EricsonStage2_6001_7000.zip", "EricsonStage2_7001_8000.zip",
                  "EricsonStage2_8001_9000.zip", "EricsonStage2_9001_10000.zip",
                  "HackettStage2_0001_1000.zip",  "HackettStage2_1001_2000.zip",
                  "HackettStage2_2001_3000.zip", "HackettStage2_3001_4000.zip",
                  "HackettStage2_4001_5000.zip", "HackettStage2_5001_6000.zip",
                  "HackettStage2_6001_7000.zip", "HackettStage2_7001_8000.zip",
                  "HackettStage2_8001_9000.zip", "HackettStage2_9001_10000.zip"))){
  xfun::download_file(i, output = paste0("bird_trees/", xfun::url_filename(i)))
}

bird_tree_files = list.files("bird_trees", full.names = T)
bird_subtrees = vector("list", length =  length(bird_tree_files))
names(bird_subtrees) = basename(bird_tree_files)
# unzip, and then extract 5 random trees from each zip file
# 50 total random trees from each backbone
for(i in 1:length(bird_tree_files)){
  x = bird_tree_files[i]
  unzip(x, file = unzip(x, list = T)$Name[1], exdir = "trees", junkpaths = T)
  tree = ape::read.tree(paste0("trees/", basename(unzip(x, list = T)$Name[1])))
  set.seed(i)
  bird_subtrees[[i]] = tree[sample(length(tree), 5)]
  cat("i = ", i, " done \n")
}

tree_bird_n100 = unlist(bird_subtrees, recursive = FALSE)
rm(bird_subtrees)

tree_bird_n100 = parallel::mclapply(tree_bird_100, function(x){
  rtrees::add_root_info(x, dplyr::filter(rtrees::classifications, taxon == "bird"))
}, mc.cores = 50)
class(tree_bird_n100) = c(class(tree_bird_n100), "multiPhylo")
# remove the trees
system("rm -R bird_trees")

usethis::use_data(tree_bird_n100, overwrite = T, compress = "xz")

# bird McTavish tree --------
tree_bird_McTavish_summary = read.nexus("https://raw.githubusercontent.com/McTavishLab/AvesData/refs/heads/main/Tree_versions/Aves_1.6/Clements2025/summary_dated_clements.nex")
# plot(tree_bird_McTavish_v1.4_summary, type = "fan", show.tip.label = F)
n_distinct(filter(rtrees::classifications, taxon == "bird")$genus)
tree_bird_McTavish_summary2 = rtrees::add_root_info(tree_bird_McTavish_summary, dplyr::filter(rtrees::classifications, taxon == "bird"))
tree_bird_McTavish = tree_bird_McTavish_summary2
usethis::use_data(tree_bird_McTavish, overwrite = T, compress = "xz")


# mammal vertlife ----
xfun::download_file("https://data.vertlife.org/mammaltree/Completed_5911sp_topoCons_FBDasZhouEtAl.zip",
                    output = "mammal_Completed_5911sp_topoCons_FBDasZhouEtAl.zip")
xfun::download_file("https://data.vertlife.org/mammaltree/Completed_5911sp_topoCons_NDexp.zip",
                    output = "Completed_5911sp_topoCons_NDexp.zip")

x = "mammal_Completed_5911sp_topoCons_NDexp.zip"
# randomly select 50 trees with Node Dating Exponential backbones
set.seed(2022)
unzip(x, file = sample(unzip(x, list = T)$Name[-1], 50), exdir = "trees/mammal", junkpaths = T)
file.remove(x)
# randomly select 50 trees with Fossil Birth Death Zhou et al. backbones
x = "vertlife_trees/mammal_Completed_5911sp_topoCons_FBDasZhouEtAl.zip"
set.seed(202208)
unzip(x, file = sample(unzip(x, list = T)$Name[-1], 50), exdir = "trees/mammal", junkpaths = T)
file.remove(x)
list.files("trees/mammal/")

tree_mammal_n100_vertlife = vector("list", length = 100)
names(tree_mammal_n100_vertlife) = list.files("trees/mammal/")
for(i in seq_along(tt <- list.files("trees/mammal/", full.names = T))){
  tree_mammal_n100_vertlife[[i]] = ape::read.tree(tt[i])
}

grep("X_", tree_mammal_n100_vertlife[[1]]$tip.label, value = T) # fossil
tree_mammal_n100_vertlife = lapply(tree_mammal_n100_vertlife, function(x){
  ape::drop.tip(x, grep("X_", tree_mammal_n100_vertlife[[1]]$tip.label, value = T))
})

tree_mammal_n100_vertlife = parallel::mclapply(tree_mammal_n100_vertlife, function(x){
  rtrees::add_root_info(x, dplyr::filter(rtrees::classifications, taxon == "mammal"))
}, mc.cores = 50)

class(tree_mammal_n100_vertlife) = c(class(tree_mammal_n100_vertlife), "multiPhylo")

system("rm -R trees/mammal")

usethis::use_data(tree_mammal_n100_vertlife, overwrite = T, compress = "xz")

# mammal PHYLACINE_1.2 ----
m_url = "https://media.githubusercontent.com/media/MegaPast2Future/PHYLACINE_1.2/master/Data/Phylogenies/Complete_phylogeny.nex"
# read mammal tree, 1000 trees
tree_mammal = ape::read.nexus(m_url)
class(tree_mammal)

set.seed(123)
nnw = sample(1:1000, 100) # 288
tree_mammal_n100_phylacine = tree_mammal[nnw]
tree_mammal_n100_phylacine = lapply(tree_mammal_n100_phylacine, rtrees::add_root_info,
                               classification = dplyr::filter(rtrees::classifications, taxon == "mammal"))
names(tree_mammal_n100_phylacine) = paste0("tree_", nnw)
class(tree_mammal_n100_phylacine) = c(class(tree_mammal_n100_phylacine), "multiPhylo")
usethis::use_data(tree_mammal_n100_phylacine, overwrite = T, compress = "xz")

# amphibian vertlife ----
xfun::download_file("https://data.vertlife.org/amphibiantree/download/amph_shl_new_Posterior_7238.1000-10000.trees.zip")
x = "amph_shl_new_Posterior_7238.1000-10000.trees.zip"

unzip(x, list = T)$Name[-c(2:3)] # .MacOS stuff
unzip(x, file = unzip(x, list = T)$Name[-c(2:3)], exdir = "trees/amphibian", junkpaths = T)

amph_tree_files = list.files("trees/amphibian", full.names = T)

tree_amphibian_n100 = vector("list", length =  length(amph_tree_files))
names(tree_amphibian_n100) = basename(amph_tree_files)

for(i in 1:length(amph_tree_files)){
  x = amph_tree_files[i]
  tree = ape::read.tree(x)
  if(grepl("Consensus", amph_tree_files[i])){
    tree_amphibian_n100[[i]]  = tree
  } else {
    set.seed(i)
    tree_amphibian_n100[[i]] = tree[sample(1:length(tree), 10)]
  }
  cat("i = ", i, " done \n")
}

tree_amphibian_n100 = unlist(tree_amphibian_n100, recursive = FALSE)
tree_amphibian_n100 = tree_amphibian_n100[-101]

tree_amphibian_n100 = lapply(tree_amphibian_n100, function(x){
  ape::drop.tip(x, "Homo_sapiens") # outgroup
})

all(unique(stringr::str_extract(tree_amphibian_n100[[1]]$tip.label, "^[^_]+")) %in%
  dplyr::filter(rtrees::classifications, taxon == "amphibian")$genus)

tree_amphibian_n100 = parallel::mclapply(tree_amphibian_n100, function(x){
  rtrees::add_root_info(x, dplyr::filter(rtrees::classifications, taxon == "amphibian"))
}, mc.cores = 50)
class(tree_amphibian_n100) = c(class(tree_amphibian_n100), "multiPhylo")
tree_amphibian_n100[[1]]$genus_family_root

usethis::use_data(tree_amphibian_n100, overwrite = T, compress = "xz")

system("rm -R trees/amphibian")

# scaled reptile (squamate) vertlife ----
xfun::download_file("https://data.vertlife.org/squamatetree/squam_shl_new_Posterior_9755.1000-10000.trees.zip")
x = "squam_shl_new_Posterior_9755.1000-10000.trees.zip"
unzip(x, list = T)
unzip(x, file = unzip(x, list = T)$Name, exdir = "trees/reptile", junkpaths = T)
file.remove(x)

rept_tree_files = list.files("trees/reptile", full.names = T)

tree_reptile_n100 = vector("list", length =  length(rept_tree_files))
names(tree_reptile_n100) = basename(rept_tree_files)

for(i in 1:length(rept_tree_files)){
  x = rept_tree_files[i]
  tree = ape::read.tree(x)
  # randomly select 10 trees from each 1000 posterior trees
  set.seed(i)
  tree_reptile_n100[[i]] = tree[sample(length(tree), 10)]
  cat("i = ", i, " done \n")
}

tree_reptile_n100 = unlist(tree_reptile_n100, recursive = FALSE)

tree_reptile_n100 = parallel::mclapply(tree_reptile_n100, function(x){
  rtrees::add_root_info(x, dplyr::filter(rtrees::classifications, taxon == "reptile"))
}, mc.cores = 50)
class(tree_reptile_n100) = c(class(tree_reptile_n100), "multiPhylo")
tree_reptile_n100[[1]]$genus_family_root

usethis::use_data(tree_reptile_n100, overwrite = T, compress = "xz")

system("rm -R trees/reptile")

# shark & ray vertlife ----
xfun::download_file("https://data.vertlife.org/sharktree/10.cal.tree.nex", output = "shark_10.cal.tree.nex")
tree_shark_ray_n100 = ape::read.nexus("shark_10.cal.tree.nex")
set.seed(2022)
tree_shark_ray_n100 = tree_shark_ray_n100[sample(1:length(tree_shark_ray_n100), 100)]
tree_shark_ray_n100 = parallel::mclapply(tree_shark_ray_n100, function(x){
  rtrees::add_root_info(x, dplyr::filter(rtrees::classifications, taxon == "shark_ray"))
}, mc.cores = 50)
class(tree_shark_ray_n100) = c(class(tree_shark_ray_n100), "multiPhylo")
tree_shark_ray_n100[[1]]$genus_family_root

usethis::use_data(tree_shark_ray_n100, overwrite = T, compress = "xz")
file.remove("shark_10.cal.tree.nex")


# butterfly ----
# https://www.nature.com/articles/s41559-023-02041-9#MOESM1
# download its supplementary data
# https://springernature.figshare.com/articles/dataset/A_global_phylogeny_of_butterflies_reveals_their_evolutionary_history_ancestral_host_plants_and_biogeographic_origins/21774899?file=39124943

x = read.nexus("~/Downloads/Data.S24.RevBayes_Papilionoidea_BDS_rates_MAP2.tre")
x
plot(x, show.tip.label = F)
x$tip.label[1:100]

x_= str_count(x$tip.label, "_")
table(x_)
x$tip.label[which(x_ == 9)]
x$tip.label[which(x_ == 8)]
xx = x$tip.label[which(x_ == 7)]

x$tip.label = str_replace(x$tip.label, "__", "_")
x$tip.label = str_replace(x$tip.label, "_mulinzii_mulinzii", "_mulinzii")
x$tip.label = str_remove_all(x$tip.label, "'")
x$tip.label = str_remove_all(x$tip.label, "[.]$")
x$tip.label = str_remove(x$tip.label, "_X_ME$|_ME$")

xx = tibble(xx = x$tip.label) |>
  separate(xx, c("x1", "x2", "family", "subfamily", "tribe", "genus", "species", "subspecies"),
           remove = F)

drop_na(xx, subspecies) # |> View()

xx = mutate(xx,
            species = ifelse(species == "c", paste(species, subspecies, sep = "-"), species),
            sp = paste(genus, species, sep = "_"))
n_distinct(xx$sp)
spd = xx$sp[which(duplicated(xx$sp))]
filter(xx, sp %in% spd) # |> View()
# remove some of the duplicated tips
spd2 = filter(xx, sp %in% spd)
tip_to_rm = group_by(spd2, sp) |>
  slice_head(n = 1) |>
  pull(xx)
x = drop.tip(x, tip_to_rm)

x$tip.label = left_join(tibble(xx = x$tip.label), xx, by = "xx")$sp
any(duplicated(x$tip.label))
plot(x, show.tip.label = F, type = "fan")

classification_butterfly = dplyr::select(xx, genus, family) |>
  distinct()

x2 = rtrees::add_root_info(x, classification = classification_butterfly)
x2$genus_family_root
tree_butterfly = x2

usethis::use_data(tree_butterfly, overwrite = T, compress = "xz")

# bees -----
"http://beetreeoflife.org/downloads/files/BEE_IQTufbs_mat6b_tplo_1001bin.zip"
"http://beetreeoflife.org/downloads/files/BEE_taxonomic_database.xlsx"

bees = read.tree("~/Downloads/BEE_IQTufbs_mat6b_tplo_1001bin.nwk")
plot(bees[[1]], type = "fan", show.tip.label = F)
tree_bee = bees[[1]]

bees_class = filter(rtrees::classifications, taxon == "bee")

all(unique(str_extract(tree_bee$tip.label, "^[^_]*")) %in% bees_class$genus)

tree_bee = rtrees::add_root_info(tree_bee, bees_class)
usethis::use_data(tree_bee, overwrite = T, compress = "xz")

set.seed(2022)
tree_bee_n100 = bees[sample(2:length(bees), 100)]
tree_bee_n100 = parallel::mclapply(tree_bee_n100, function(x){
  rtrees::add_root_info(x, bees_class)
}, mc.cores = 10)
class(tree_bee_n100) = c(class(tree_bee_n100), "multiPhylo")
tree_bee_n100[[1]]$genus_family_root

usethis::use_data(tree_bee_n100, overwrite = T, compress = "xz")


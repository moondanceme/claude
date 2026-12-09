################################################################################
# 单细胞 Seurat V5 流程：RA vs RA-ILD 外周血
#
# 第 1–5 步基于你的读取代码，改动以【改】标出：
#   - QC 挪到每个样本内部做（阈值都是固定值，结果与合并后过滤一致），
#     这样可以在 merge 之前按样本检测双细胞
#   - 外周血加算红细胞基因比例 HB_percent
#   - merge 时加 add.cell.ids，避免不同样本的 barcode 重名
#   - 检查 Excel 中是否有重复样本编号
# 第 6 步以后接上一版修订脚本中通用的部分。肿瘤相关的步骤（上皮亚群、inferCNV、
# CytoTRACE、肺上皮 marker、癌 vs 癌旁）不适用于外周血，已经删除。
################################################################################

## ============================ 0. 环境与路径 ============================
suppressPackageStartupMessages({
  library(Seurat)
  library(readxl)
  library(harmony)
  library(tidyverse)
  library(patchwork)
})

set.seed(1234)
options(future.globals.maxSize = 8 * 1024^3)

proj_dir <- getwd()                              # 改成项目所在目录
all_dir  <- file.path(proj_dir, "all")
out_dir  <- file.path(proj_dir, "results")
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

group_levels <- c("RA", "RA-ILD")

# 按 cluster 批量注释：mapping 写成 list(细胞类型 = c(cluster编号))
annotate_clusters <- function(obj, cluster_col, mapping, new_col) {
  lut <- setNames(rep(names(mapping), lengths(mapping)), unlist(mapping))
  cl  <- as.character(obj@meta.data[[cluster_col]])
  lab <- unname(lut[cl])
  lab[is.na(lab)] <- "Unknown"
  if (any(lab == "Unknown"))
    warning("有 cluster 未被注释：", paste(unique(cl[lab == "Unknown"]), collapse = ", "))
  obj[[new_col]] <- lab
  obj
}

# msigdbr 10.x 把 category 改名为 collection，兼容新旧版本
get_msig <- function(collection, subcollection = NULL) {
  if (packageVersion("msigdbr") >= "10.0.0") {
    msigdbr::msigdbr(species = "Homo sapiens", collection = collection, subcollection = subcollection)
  } else {
    msigdbr::msigdbr(species = "Homo sapiens", category = collection, subcategory = subcollection)
  }
}


## ============================ 1. 读取样本表并匹配目录 ============================
sample_xlsx <- read_excel(file.path(proj_dir, "样本明细_all.xlsx"))
sample_xlsx <- subset(sample_xlsx, 真实分组 %in% group_levels & 组织类型 == "外周血")

# 【改】重复的样本编号会在 seurat_list[[sample_id]] 处被静默覆盖
dup_ids <- sample_xlsx$样本编号[duplicated(sample_xlsx$样本编号)]
if (length(dup_ids) > 0) stop("Excel 中样本编号重复：", paste(unique(dup_ids), collapse = ", "))

cat("\n纳入样本分组总览：\n")
print(table(sample_xlsx$真实分组))

existing_dirs <- list.dirs(all_dir, full.names = FALSE, recursive = FALSE)
existing_dirs <- existing_dirs[existing_dirs != ""]
dir_clean <- setNames(gsub("\\.filtered_feature_bc_matrix$", "", existing_dirs), existing_dirs)

normalize_id <- function(x) gsub("_", "-", x)    # 【改】改名，避免与 Seurat 函数同名造成混淆
sample_xlsx$norm_id <- normalize_id(sample_xlsx$样本编号)
norm_dir_clean <- setNames(normalize_id(dir_clean), names(dir_clean))
sample_xlsx$folder <- names(norm_dir_clean)[match(sample_xlsx$norm_id, norm_dir_clean)]

unmatched <- sample_xlsx[is.na(sample_xlsx$folder), ]
if (nrow(unmatched) > 0)
  warning("以下样本在 all/ 下找不到对应目录：", paste(unmatched$样本编号, collapse = ", "))
sample_xlsx <- sample_xlsx[!is.na(sample_xlsx$folder), ]


## ============================ 2. 逐个读取 + 样本内 QC 指标 ============================
hb_candidates <- c("HBA1", "HBA2", "HBB", "HBD", "HBE1", "HBG1", "HBG2", "HBM", "HBQ1", "HBZ")

seurat_list <- list()
for (i in seq_len(nrow(sample_xlsx))) {
  sample_id <- sample_xlsx$样本编号[i]
  group     <- sample_xlsx$真实分组[i]
  data_dir  <- file.path(all_dir, sample_xlsx$folder[i])

  if (!dir.exists(data_dir)) { warning("目录不存在: ", data_dir); next }

  counts <- Read10X(data.dir = data_dir)
  # Read10X 遇到含多种 feature（如 CITE-seq 抗体）的数据会返回 list
  if (is.list(counts)) counts <- counts[["Gene Expression"]]

  obj <- CreateSeuratObject(counts = counts, project = sample_id, assay = "RNA",
                            min.cells = 3, min.features = 200)
  obj$Sample <- sample_id
  obj$Group  <- group

  obj[["percent.mt"]] <- PercentageFeatureSet(obj, pattern = "^MT-")
  obj[["percent.rb"]] <- PercentageFeatureSet(obj, pattern = "^RP[SL]")
  obj[["HB_percent"]] <- PercentageFeatureSet(obj, features = intersect(hb_candidates, rownames(obj)))  # 【改】外周血需关注红细胞污染

  seurat_list[[sample_id]] <- obj
  message(sprintf("  %-30s  group: %-6s  cells: %-6d  genes: %d",
                  sample_id, group, ncol(obj), nrow(obj)))
}
message("\n共读取 ", length(seurat_list), " 个样本")


## ============================ 3. 质控前分布 + 过滤 ============================
qc_feats <- c("nFeature_RNA", "nCount_RNA", "percent.mt", "percent.rb", "HB_percent")
qc_df <- map_dfr(seurat_list, ~ .x@meta.data[, c("Sample", "Group", qc_feats)])
p_qc <- qc_df |>
  pivot_longer(all_of(qc_feats)) |>
  ggplot(aes(Sample, value, fill = Group)) +
  geom_violin(scale = "width") +
  facet_wrap(~ name, scales = "free_y", ncol = 1) +
  theme_bw() + theme(axis.text.x = element_text(angle = 90, hjust = 1, vjust = 0.5))
ggsave(file.path(out_dir, "QC_before.pdf"), p_qc, width = max(8, 0.4 * length(seurat_list)), height = 14)

# 阈值沿用你的设置；HB 过滤先注释，看完 QC_before.pdf 中的 HB 分布再决定
seurat_list <- lapply(seurat_list, function(x) {
  subset(x, subset = nFeature_RNA > 200 & nFeature_RNA < 4000 &
                     nCount_RNA < 50000 &
                     percent.mt < 15
                     # & HB_percent < 5
         )
})
print(sapply(seurat_list, ncol))


## ============================ 4. 双细胞检测（按样本，可选）============================
# 双细胞只在同一个 10x 通道内形成，必须在 merge 前逐样本检测
run_doublet <- TRUE
if (run_doublet) {
  library(DoubletFinder)
  seurat_list <- lapply(seurat_list, function(x) {
    x <- NormalizeData(x, verbose = FALSE) |>
      FindVariableFeatures(verbose = FALSE) |>
      ScaleData(verbose = FALSE) |>
      RunPCA(verbose = FALSE) |>
      FindNeighbors(dims = 1:20, verbose = FALSE) |>
      FindClusters(resolution = 0.3, verbose = FALSE)

    sweep <- paramSweep(x, PCs = 1:20, sct = FALSE)
    bcmvn <- find.pK(summarizeSweep(sweep, GT = FALSE))
    pK    <- as.numeric(as.character(bcmvn$pK[which.max(bcmvn$BCmetric)]))

    rate <- ncol(x) / 1000 * 0.008              # 10x 经验值：每回收 1000 个细胞约 0.8%
    nExp <- round(rate * ncol(x) * (1 - modelHomotypic(x$seurat_clusters)))

    x <- doubletFinder(x, PCs = 1:20, pN = 0.25, pK = pK, nExp = nExp,
                       reuse.pANN = NULL, sct = FALSE)   # 旧版(<2.0.4)用 reuse.pANN = FALSE
    df_col <- grep("^DF.classifications", colnames(x@meta.data), value = TRUE)
    x$doublet <- x@meta.data[[df_col]]
    x@meta.data <- x@meta.data[, !grepl("^(DF.classifications|pANN|RNA_snn_res|seurat_clusters)",
                                        colnames(x@meta.data))]
    DietSeurat(x, layers = "counts")             # 丢掉样本内临时的 data/scale.data/PCA
  })
  print(sapply(seurat_list, function(x) table(x$doublet)))
  seurat_list <- lapply(seurat_list, function(x) subset(x, subset = doublet == "Singlet"))
}


## ============================ 5. 合并 + 标准化 + PCA ============================
# 【改】加 add.cell.ids：不加时不同样本的相同 barcode 会被自动改名，细胞名难以追溯
scRNA <- merge(seurat_list[[1]], y = seurat_list[-1],
               add.cell.ids = names(seurat_list), project = "scRNA_RA_ILD")
rm(seurat_list); gc()

scRNA$Group <- factor(scRNA$Group, levels = group_levels)   # merge 后重新设因子顺序
message(sprintf("QC 后: %d cells, %d genes", ncol(scRNA), nrow(scRNA)))
print(table(scRNA$Sample, scRNA$Group))

# merge 后 layers 按样本(orig.ident)拆分，正好用于下面的整合
scRNA <- NormalizeData(scRNA)
scRNA <- FindVariableFeatures(scRNA, nfeatures = 2000)
# 沿用你的回归设置。回归两个变量在细胞多时很慢；percent.rb 在血细胞亚群之间本身有差异，
# 回归可能削弱 T/B/单核之间的区分，可以对比不回归的结果
scRNA <- ScaleData(scRNA, vars.to.regress = c("percent.mt", "percent.rb"))
scRNA <- RunPCA(scRNA, npcs = 50, verbose = FALSE)
ElbowPlot(scRNA, ndims = 50)

saveRDS(scRNA, file.path(out_dir, "scRNA_preHarmony.rds"))
# scRNA <- readRDS(file.path(out_dir, "scRNA_preHarmony.rds"))   # 从这里接着跑


## ============================ 6. Harmony 整合 ============================
# 批次变量 = Sample（layers 已按样本拆分）。
# 如果 Excel 里有测序批次列，且一个批次包含多个样本，可以改按批次拆分后再整合：
#   scRNA[["RNA"]] <- JoinLayers(scRNA[["RNA"]]); scRNA[["RNA"]] <- split(scRNA[["RNA"]], f = scRNA$batch)
# 注意：如果某个批次只含一种分组(全是 RA 或全是 RA-ILD)，批次与分组混杂，整合会抹掉分组差异
scRNA <- IntegrateLayers(scRNA, method = HarmonyIntegration, orig.reduction = "pca",
                         new.reduction = "harmony", verbose = FALSE)
scRNA[["RNA"]] <- JoinLayers(scRNA[["RNA"]])


## ============================ 7. 聚类与 UMAP ============================
dims_use <- 1:20                                 # 参考 ElbowPlot 调整
scRNA <- FindNeighbors(scRNA, reduction = "harmony", dims = dims_use)
scRNA <- FindClusters(scRNA, resolution = seq(0.1, 1.0, by = 0.1))
scRNA <- RunUMAP(scRNA, reduction = "harmony", dims = dims_use)

library(clustree)
clustree(scRNA, prefix = "RNA_snn_res.")

# FindClusters 跑多个分辨率后 seurat_clusters 存的是最后一个(1.0)，这里显式同步
res_use <- "RNA_snn_res.0.5"
Idents(scRNA) <- res_use
scRNA$seurat_clusters <- scRNA[[res_use, drop = TRUE]]
table(Idents(scRNA))

p_umap <- (DimPlot(scRNA, group.by = "Sample") + ggtitle("Sample")) +
          (DimPlot(scRNA, group.by = "Group", shuffle = TRUE) + ggtitle("Group")) +
          (DimPlot(scRNA, label = TRUE) + ggtitle(res_use)) +
          plot_layout(ncol = 2)
ggsave(file.path(out_dir, "UMAP_overview.pdf"), p_umap, width = 16, height = 12)
DimPlot(scRNA, split.by = "Group", label = TRUE)

# 细胞周期：只做检查，不改 Idents
scRNA <- CellCycleScoring(scRNA, s.features = cc.genes.updated.2019$s.genes,
                          g2m.features = cc.genes.updated.2019$g2m.genes, set.ident = FALSE)
DimPlot(scRNA, group.by = "Phase")

saveRDS(scRNA, file.path(out_dir, "scRNA_clustered.rds"))


## ============================ 8. 细胞注释 ============================
# ---- 8.1 SingleR：外周血用 MonacoImmuneData（免疫细胞参考更细）----
library(SingleR); library(celldex)
monaco <- MonacoImmuneData()
sr <- SingleR(test = GetAssayData(scRNA, layer = "data"), ref = monaco,
              labels = monaco$label.main, clusters = Idents(scRNA))
sr_lab <- setNames(ifelse(is.na(sr$pruned.labels), paste0("Unassigned_", rownames(sr)), sr$pruned.labels),
                   rownames(sr))
scRNA$celltype_singleR <- unname(sr_lab[as.character(Idents(scRNA))])
data.frame(cluster = rownames(sr), singleR = sr_lab)

# ---- 8.2 PBMC 经典 marker ----
pbmc_markers <- c("CD3D", "CD3E",                    # T
                  "IL7R", "CCR7", "CD4",             # CD4 T / naive
                  "CD8A", "CD8B",                    # CD8 T
                  "GNLY", "NKG7", "KLRD1",           # NK
                  "MS4A1", "CD79A",                  # B
                  "MZB1", "JCHAIN",                  # 浆细胞
                  "CD14", "LYZ", "S100A8",           # 经典单核
                  "FCGR3A", "MS4A7",                 # 非经典单核
                  "FCER1A", "CD1C", "CLEC10A",       # cDC
                  "LILRA4", "IL3RA",                 # pDC
                  "PPBP", "PF4",                     # 血小板
                  "HBB", "HBA1")                     # 红细胞
DotPlot(scRNA, features = pbmc_markers) + coord_flip() + theme_bw() +
  theme(panel.grid = element_blank(), axis.text.x = element_text(angle = 90, hjust = 1, vjust = 0.5)) +
  labs(x = NULL, y = NULL) +
  scale_color_gradientn(colours = c("#330066", "#336699", "#66CC66", "#FFCC33"))

# ---- 8.3 手工注释：根据上面的 DotPlot 和 SingleR 结果填写 cluster 编号 ----
celltype_map <- list(
  # "CD4+ T"          = c(),
  # "CD8+ T"          = c(),
  # "NK"              = c(),
  # "B"               = c(),
  # "Plasma"          = c(),
  # "CD14+ Monocyte"  = c(),
  # "CD16+ Monocyte"  = c(),
  # "cDC"             = c(),
  # "pDC"             = c(),
  # "Platelet"        = c()
)
if (length(unlist(celltype_map)) == 0) stop("请先根据 marker 填写 celltype_map 中的 cluster 编号")
scRNA <- annotate_clusters(scRNA, "seurat_clusters", celltype_map, new_col = "celltype")
Idents(scRNA) <- "celltype"
DimPlot(scRNA, label = TRUE, repel = TRUE)

# 血小板、红细胞通常是污染，分析前可去掉：
# scRNA <- subset(scRNA, subset = celltype %in% c("Platelet", "Erythrocyte"), invert = TRUE)

saveRDS(scRNA, file.path(out_dir, "scRNA_annotated.rds"))


## ============================ 9. 细胞比例：RA vs RA-ILD ============================
# 以"样本"为单位比较比例，不在细胞层面做检验（细胞层面的 P 值会被细胞数放大）
prop_df <- scRNA@meta.data |>
  count(Sample, Group, celltype) |>
  complete(nesting(Sample, Group), celltype, fill = list(n = 0)) |>   # 补上计数为 0 的组合
  group_by(Sample) |>
  mutate(prop = n / sum(n)) |>
  ungroup()
write_csv(prop_df, file.path(out_dir, "celltype_proportion_by_sample.csv"))

p_prop <- ggplot(prop_df, aes(Group, prop, fill = Group)) +
  geom_boxplot(outlier.shape = NA, alpha = 0.6) +
  geom_jitter(width = 0.15, size = 1.5) +
  facet_wrap(~ celltype, scales = "free_y") +
  ggpubr::stat_compare_means(method = "wilcox.test", label = "p.format") +
  theme_bw() + labs(x = NULL, y = "Proportion")
ggsave(file.path(out_dir, "celltype_proportion_RA_vs_RAILD.pdf"), p_prop, width = 12, height = 9)

ggplot(prop_df, aes(Sample, prop, fill = celltype)) +
  geom_col() + facet_grid(~ Group, scales = "free_x", space = "free_x") +
  theme_bw() + theme(axis.text.x = element_text(angle = 90, hjust = 1, vjust = 0.5)) +
  labs(x = NULL, y = "Proportion")


## ============================ 10. 伪 bulk 差异分析（每种细胞类型：RA-ILD vs RA）============================
library(DESeq2)
# AggregateExpression 会把 "_" 换成 "-"，并给数字开头的名字加前缀，先做一个安全的样本 ID
scRNA$pb_id <- paste0("S", gsub("_", "-", scRNA$Sample))
min_cells <- 10                                   # 每个样本该细胞类型至少多少个细胞才纳入

deg_list <- list()
for (ct in sort(unique(scRNA$celltype))) {
  sub  <- subset(scRNA, cells = colnames(scRNA)[scRNA$celltype == ct])
  keep <- names(which(table(sub$pb_id) >= min_cells))
  if (length(keep) < 4) { message("跳过 ", ct, "：可用样本不足"); next }
  sub  <- subset(sub, cells = colnames(sub)[sub$pb_id %in% keep])
  cd   <- sub@meta.data |> distinct(pb_id, Group) |> column_to_rownames("pb_id")
  if (any(table(cd$Group) < 2)) {
    message("跳过 ", ct, "：可用样本不足"); next
  }
  pb <- AggregateExpression(sub, assays = "RNA", group.by = "pb_id")$RNA
  cd <- cd[colnames(pb), , drop = FALSE]
  dds <- DESeqDataSetFromMatrix(round(as.matrix(pb)), colData = cd, design = ~ Group)
  dds <- dds[rowSums(counts(dds) >= 10) >= 2, ]
  dds <- DESeq(dds, quiet = TRUE)
  deg_list[[ct]] <- results(dds, contrast = c("Group", "RA-ILD", "RA")) |>
    as.data.frame() |> rownames_to_column("gene") |> mutate(celltype = ct) |> arrange(padj)
}
deg_all <- bind_rows(deg_list)
write_csv(deg_all, file.path(out_dir, "pseudobulk_DEG_RAILD_vs_RA.csv"))
deg_all |> filter(padj < 0.05) |> count(celltype)


## ============================ 11. 感兴趣细胞亚群再聚类 ============================
sub_type <- "CD14+ Monocyte"                      # 改成要细分的细胞类型
sub <- subset(scRNA, idents = sub_type)
sub <- DietSeurat(sub, layers = c("counts", "data"))
sub[["RNA"]] <- split(sub[["RNA"]], f = sub$Sample)
sub <- FindVariableFeatures(sub) |> ScaleData() |> RunPCA(verbose = FALSE)
sub <- IntegrateLayers(sub, method = HarmonyIntegration, orig.reduction = "pca",
                       new.reduction = "harmony", verbose = FALSE)
sub[["RNA"]] <- JoinLayers(sub[["RNA"]])
sub <- FindNeighbors(sub, reduction = "harmony", dims = 1:20) |>
  FindClusters(resolution = 0.3) |>
  RunUMAP(reduction = "harmony", dims = 1:20)
DimPlot(sub, label = TRUE) + DimPlot(sub, group.by = "Group", shuffle = TRUE)

sub_markers <- FindAllMarkers(sub, only.pos = TRUE, logfc.threshold = 0.25, min.pct = 0.25) |>
  filter(p_val_adj < 0.05)
sub_top10 <- sub_markers |> group_by(cluster) |> slice_max(avg_log2FC, n = 10)
write_csv(sub_top10, file.path(out_dir, paste0("sub_", make.names(sub_type), "_markers_top10.csv")))
saveRDS(sub, file.path(out_dir, paste0("sub_", make.names(sub_type), ".rds")))


## ============================ 12. 通路评分 ============================
score_dir <- file.path(out_dir, "scoring")
dir.create(score_dir, showWarnings = FALSE)

hallmark <- get_msig("H")
hallmark_list <- split(hallmark$gene_symbol, hallmark$gs_name) |> lapply(unique)

# ---- 12.1 ssGSEA：按"样本 × 细胞类型"取平均表达，保留样本层面的重复 ----
library(GSVA)
scRNA$ct_sample <- paste(scRNA$celltype, scRNA$Sample, sep = "|")
avg <- AverageExpression(scRNA, group.by = "ct_sample", assays = "RNA", layer = "data")$RNA
avg <- as.matrix(avg[rowSums(avg) > 0, ])
if (packageVersion("GSVA") >= "1.50.0") {
  ssgsea_res <- gsva(ssgseaParam(avg, hallmark_list))
} else {
  ssgsea_res <- gsva(avg, hallmark_list, method = "ssgsea")
}
write.csv(ssgsea_res, file.path(score_dir, "ssgsea_hallmark_celltype_by_sample.csv"))
# 之后可在每种细胞类型内，用 limma 或 wilcox 比较 RA-ILD 与 RA 样本的通路得分

# ---- 12.2 AddModuleScore：每个细胞 ----
scRNA <- AddModuleScore(scRNA, features = hallmark_list, name = "HM")
hm_cols <- paste0("HM", seq_along(hallmark_list))
colnames(scRNA@meta.data)[match(hm_cols, colnames(scRNA@meta.data))] <- names(hallmark_list)
DotPlot(scRNA, features = c("HALLMARK_INTERFERON_ALPHA_RESPONSE", "HALLMARK_INTERFERON_GAMMA_RESPONSE",
                            "HALLMARK_TNFA_SIGNALING_VIA_NFKB", "HALLMARK_IL6_JAK_STAT3_SIGNALING",
                            "HALLMARK_INFLAMMATORY_RESPONSE"),
        split.by = "Group", cols = c("#4DBBD5", "#E64B35")) + coord_flip()

# ---- 12.3 AUCell（可选，结果与 AddModuleScore 互相印证）----
library(AUCell)
aucell_sets <- hallmark_list[c("HALLMARK_INTERFERON_ALPHA_RESPONSE", "HALLMARK_INTERFERON_GAMMA_RESPONSE",
                               "HALLMARK_TNFA_SIGNALING_VIA_NFKB", "HALLMARK_IL6_JAK_STAT3_SIGNALING")]
rankings  <- AUCell_buildRankings(GetAssayData(scRNA, layer = "data"), plotStats = FALSE)
cells_auc <- AUCell_calcAUC(aucell_sets, rankings, aucMaxRank = ceiling(nrow(rankings) * 0.05))
auc_mat <- getAUC(cells_auc)
for (gs in rownames(auc_mat)) scRNA[[paste0("AUC_", gs)]] <- auc_mat[gs, colnames(scRNA)]
FeaturePlot(scRNA, features = paste0("AUC_", rownames(auc_mat)), ncol = 2) &
  viridis::scale_color_viridis(option = "A")

saveRDS(scRNA, file.path(out_dir, "scRNA_scored.rds"))

sessionInfo()

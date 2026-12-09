################################################################################
# 单细胞 Seurat V5 标准流程（修订版）
# 数据：GSE132771，癌(T) / 癌旁(N) 各 2 例：P32N P32T P33N P33T
#
# 修订原则：
#   1) 所有路径集中在开头定义，不在中途 setwd()
#   2) 去掉重复/演示性代码（重复 library、重复 save/load、两种整合都跑等）
#   3) 修正会导致结果出错的 bug（见同目录《修改说明.md》，代码中以【改】标出）
#   4) 双细胞检测挪到 QC 阶段、按样本进行
#   5) 安装命令统一放到下方"安装"区块，默认注释，不在流程里反复安装
################################################################################

## ============================ 0. 环境与路径 ============================
# ---- 安装（只需运行一次，默认注释）----
# install.packages(c("Seurat", "harmony", "tidyverse", "patchwork", "clustree",
#                    "gplots", "ggpubr", "pheatmap", "msigdbr", "viridis"))
# BiocManager::install(c("GSVA", "AUCell", "SingleR", "celldex", "infercnv",
#                        "clusterProfiler"))
# remotes::install_github("chris-mcginnis-ucsf/DoubletFinder")   # V5 用官方最新版即可
# remotes::install_github("immunogenomics/presto")              # 加速 FindAllMarkers
# remotes::install_github("cole-trapnell-lab/monocle3")
# CytoTRACE 0.3.3 需本地安装；已有 CytoTRACE2，建议优先考虑

suppressPackageStartupMessages({
  library(Seurat)
  library(harmony)
  library(tidyverse)   # 已包含 dplyr / ggplot2 / stringr / tibble / readr
  library(patchwork)
})

set.seed(1234)                                   # 【改】保证 UMAP/聚类/抽样可复现
options(future.globals.maxSize = 8 * 1024^3)

proj_dir <- "/Users/pc/Documents/桓大仙/sync/空转/GSE132771"
data_dir <- file.path(proj_dir, "单细胞数据")       # 【改】读数据和工作目录原来一个 Mac 一个 Windows 路径
out_dir  <- file.path(proj_dir, "results")
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
setwd(proj_dir)                                  # 整个脚本只 setwd 这一次

species <- "human"                               # 小鼠改为 "mouse"

# ---- 通用小工具 ----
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

# msigdbr 10.x 改了参数名（category -> collection），这里兼容新旧版本
get_msig <- function(collection, subcollection = NULL,
                     species_name = ifelse(species == "human", "Homo sapiens", "Mus musculus")) {
  if (packageVersion("msigdbr") >= "10.0.0") {
    msigdbr::msigdbr(species = species_name, collection = collection, subcollection = subcollection)
  } else {
    msigdbr::msigdbr(species = species_name, category = collection, subcategory = subcollection)
  }
}


## ============================ 1. 批量读取 ============================
sample_ids <- list.files(data_dir)
sample_ids
# [1] "P32N" "P32T" "P33N" "P33T"

scRNAlist <- lapply(sample_ids, function(s) {
  counts <- Read10X(data.dir = file.path(data_dir, s))
  CreateSeuratObject(counts, project = s, min.cells = 3, min.features = 200)
})
names(scRNAlist) <- sample_ids


## ============================ 2. 线粒体 / 红细胞 / 核糖体比例 ============================
mt_pattern   <- if (species == "human") "^MT-"       else "^mt-"
ribo_pattern <- if (species == "human") "^RP[SL]"    else "^Rp[sl]"
hb_candidates <- if (species == "human") {
  c("HBA1", "HBA2", "HBB", "HBD", "HBE1", "HBG1", "HBG2", "HBM", "HBQ1", "HBZ")
} else {
  c("Hba-a1", "Hba-a2", "Hbb-bs", "Hbb-bt", "Hbb-b1", "Hbb-b2", "Hbb-y", "Hba-x", "Hbq1a", "Hbq1b")
}

scRNAlist <- lapply(scRNAlist, function(sc) {
  sc[["mt_percent"]]   <- PercentageFeatureSet(sc, pattern = mt_pattern)
  sc[["ribo_percent"]] <- PercentageFeatureSet(sc, pattern = ribo_pattern)
  hb <- intersect(hb_candidates, rownames(sc))   # 【改】match + is.na 三步合并为一步
  sc[["HB_percent"]]   <- PercentageFeatureSet(sc, features = hb)
  sc
})


## ============================ 3. 质控前小提琴图 ============================
qc_feats <- c("nFeature_RNA", "nCount_RNA", "mt_percent", "HB_percent")
violin_before <- lapply(scRNAlist, VlnPlot, features = qc_feats, pt.size = 0.01, ncol = 4)
violin_before[["P32T"]]
ggsave(file.path(out_dir, "QC_violin_before.pdf"),
       wrap_plots(violin_before, ncol = 1), width = 14, height = 4 * length(violin_before))


## ============================ 4. 过滤低质量细胞 ============================
# 阈值没有统一标准，需结合上面的分布图调整
scRNAlist <- lapply(scRNAlist, function(x) {
  subset(x, subset = nFeature_RNA > 300 & nFeature_RNA < 7000 &
                     nCount_RNA > 1000 & nCount_RNA < quantile(x$nCount_RNA, 0.97) &
                     mt_percent < 10 &
                     HB_percent < 3)
})
sapply(scRNAlist, ncol)


## ============================ 5. 双细胞检测（按样本，可选）============================
# 【改】原脚本在上皮细胞亚群里跑 DoubletFinder，有三个问题：
#   (a) 双细胞只会在同一个 10x 通道里产生，应按样本分别检测；
#   (b) 在已提取的亚群里检测会漏掉大量异型双细胞（如上皮-免疫）；
#   (c) 7.5% 双细胞率对应 ~10000 个上样细胞，不能套用到 2000 多个细胞的亚群上。
# 因此放到 QC 之后、merge 之前，对每个样本单独做。
run_doublet <- TRUE
if (run_doublet) {
  library(DoubletFinder)
  scRNAlist <- lapply(scRNAlist, function(x) {
    x <- NormalizeData(x, verbose = FALSE) |>
      FindVariableFeatures(verbose = FALSE) |>
      ScaleData(verbose = FALSE) |>
      RunPCA(verbose = FALSE) |>
      FindNeighbors(dims = 1:20, verbose = FALSE) |>
      FindClusters(resolution = 0.3, verbose = FALSE)

    sweep  <- paramSweep(x, PCs = 1:20, sct = FALSE)
    bcmvn  <- find.pK(summarizeSweep(sweep, GT = FALSE))
    pK     <- as.numeric(as.character(bcmvn$pK[which.max(bcmvn$BCmetric)]))

    rate   <- ncol(x) / 1000 * 0.008             # 10x 经验值：每回收 1000 个细胞约 0.8%
    homo   <- modelHomotypic(x$seurat_clusters)
    nExp   <- round(rate * ncol(x) * (1 - homo))

    x <- doubletFinder(x, PCs = 1:20, pN = 0.25, pK = pK, nExp = nExp,
                       reuse.pANN = NULL, sct = FALSE)   # 新版用 NULL；旧版(<2.0.4)用 FALSE
    # 【改】不再手抄 "DF.classifications_0.25_0.005_126" 这种列名，自动查找
    df_col <- grep("^DF.classifications", colnames(x@meta.data), value = TRUE)
    x$doublet <- x@meta.data[[df_col]]
    x@meta.data <- x@meta.data[, !grepl("^(DF.classifications|pANN)", colnames(x@meta.data))]
    x
  })
  lapply(scRNAlist, function(x) table(x$doublet))
  # 保守做法：先注释掉下一行，只保留 doublet 标记，聚类后在 UMAP 上确认再删除
  scRNAlist <- lapply(scRNAlist, function(x) subset(x, subset = doublet == "Singlet"))
}


## ============================ 6. 合并 + 分组 ============================
sce <- merge(x = scRNAlist[[1]], y = scRNAlist[-1], add.cell.ids = sample_ids)
rm(scRNAlist); gc()

# 【改】直接由 orig.ident 生成分组，不再拆分细胞名
sce$group   <- ifelse(str_detect(sce$orig.ident, "N$"), "normal", "tumor")
sce$patient <- str_remove(sce$orig.ident, "[NT]$")
table(sce$orig.ident, sce$group)

# 【改】原来 group.by 默认就是 orig.ident，再 split.by 同一变量是重复的
p_qc_after <- VlnPlot(sce, features = qc_feats, group.by = "orig.ident", pt.size = 0, ncol = 4)
ggsave(file.path(out_dir, "QC_violin_after.pdf"), p_qc_after, width = 14, height = 4)


## ============================ 7. 标准化 / 高变基因 / PCA ============================
sce <- NormalizeData(sce) |>
  FindVariableFeatures(nfeatures = 2000) |>
  ScaleData() |>                 # 【改】已按 mt<10% 过滤，默认不再回归 mt（回归很慢，且可能抹掉生物学差异）
  RunPCA(verbose = FALSE)        #      如确有需要：ScaleData(vars.to.regress = "mt_percent")
ElbowPlot(sce, ndims = 50)


## ============================ 8. 整合去批次 ============================
# 【改】原脚本 CCA 和 Harmony 都跑了，但后面只用 Harmony，CCA 白白耗时，这里只保留一种。
# 注意：layers 按 orig.ident 拆分，等于把"肿瘤/癌旁"也当作批次去除了。
# 本数据 T/N 来自同一病人，更合理的批次变量是 patient：
sce[["RNA"]] <- JoinLayers(sce[["RNA"]])
sce[["RNA"]] <- split(sce[["RNA"]], f = sce$patient)

integ_method <- HarmonyIntegration     # 可换 CCAIntegration / RPCAIntegration / FastMNNIntegration
red_name     <- "harmony"
sce <- IntegrateLayers(sce, method = integ_method, orig.reduction = "pca",
                       new.reduction = red_name, verbose = FALSE)
sce[["RNA"]] <- JoinLayers(sce[["RNA"]])


## ============================ 9. 聚类与降维 ============================
dims_use <- 1:20
sce <- FindNeighbors(sce, reduction = red_name, dims = dims_use)
sce <- FindClusters(sce, resolution = seq(0.1, 1.0, by = 0.1))
sce <- RunUMAP(sce, reduction = red_name, dims = dims_use)
# sce <- RunTSNE(sce, reduction = red_name, dims = dims_use)   # 【改】与 UMAP 重复，按需再跑

library(clustree)
clustree(sce, prefix = "RNA_snn_res.")

# 【改】FindClusters 跑多个分辨率后，seurat_clusters 存的是最后一个(1.0)，
#      这里显式同步，否则后面按 seurat_clusters 注释会对不上
res_use <- "RNA_snn_res.0.2"
Idents(sce) <- res_use
sce$seurat_clusters <- sce[[res_use, drop = TRUE]]
table(Idents(sce))

p_umap <- (DimPlot(sce, group.by = "orig.ident") + ggtitle("Sample")) +
          (DimPlot(sce, group.by = "group")      + ggtitle("Group")) +
          (DimPlot(sce, label = TRUE)            + ggtitle(res_use)) +
          plot_layout(ncol = 2)                  # 【改】CombinePlots 已弃用，改用 patchwork
ggsave(file.path(out_dir, "UMAP_overview.pdf"), p_umap, width = 14, height = 12)
DimPlot(sce, split.by = "group")


## ============================ 10. 细胞周期（检查用）============================
# 【改】set.ident = TRUE 会把 Idents 改成 G1/S/G2M，原脚本之后又执行了
#      sce$seurat_clusters <- Idents(sce)，导致 cluster 全被替换成周期时相，注释全部出错。
sce <- CellCycleScoring(sce,
                        s.features   = cc.genes.updated.2019$s.genes,   # 【改】用更新后的基因表
                        g2m.features = cc.genes.updated.2019$g2m.genes,
                        set.ident    = FALSE)
DimPlot(sce, group.by = "Phase")
DimPlot(sce, group.by = "Phase", reduction = "pca")
# 若周期明显驱动聚类，再考虑回归：
# sce <- ScaleData(sce, vars.to.regress = c("S.Score", "G2M.Score"))

saveRDS(sce, file.path(out_dir, "sce_clustered.rds"))   # 【改】只存一次，不再紧接着 load
# sce <- readRDS(file.path(out_dir, "sce_clustered.rds"))


## ============================ 11. 大类注释 ============================
# ---- 11.1 SingleR 自动注释作为参考（原第20步，挪到这里与手工注释互相印证）----
library(SingleR); library(celldex)
hpca <- HumanPrimaryCellAtlasData()
sr <- SingleR(test = GetAssayData(sce, layer = "data"), ref = hpca,
              labels = hpca$label.main, clusters = Idents(sce))
# 【改】用 rownames(sr) 对应 cluster，不依赖 levels 顺序；NA(低置信) 保留 cluster 号
sr_lab <- setNames(ifelse(is.na(sr$pruned.labels), paste0("Unassigned_", rownames(sr)), sr$pruned.labels),
                   rownames(sr))
sce$celltype_singleR <- unname(sr_lab[as.character(Idents(sce))])
plotScoreHeatmap(sr)

# ---- 11.2 marker 气泡图 ----
main_markers <- c("EPCAM", "KRT8", "KRT18",         # 上皮
                  "PTPRC",                          # 免疫
                  "PECAM1", "CLDN5", "VWF",         # 内皮
                  "COL1A2", "DCN", "LUM")           # 成纤维/间质
DotPlot(sce, features = main_markers) + coord_flip() + theme_bw() +
  theme(panel.grid = element_blank(), axis.text.x = element_text(angle = 90, hjust = 1, vjust = 0.5)) +
  labs(x = NULL, y = NULL) +
  scale_color_gradientn(colours = c("#330066", "#336699", "#66CC66", "#FFCC33"))

# ---- 11.3 手工注释（cluster 编号需按自己的结果修改）----
# 【改】原代码 data.frame + for 循环，且 ClusterID=0:13 写死；改为列表映射 + 未注释 cluster 自动报警
sce <- annotate_clusters(sce, "seurat_clusters", new_col = "celltype", mapping = list(
  "Immune cells"     = c(0, 2, 3, 4, 5, 7, 8, 9, 11),
  "Epithelial cells" = c(1, 10, 12, 13),
  "Endothelial/Mesenchymal cells" = c(6)    # 建议用更多 marker 再拆分
))
Idents(sce) <- "celltype"
DimPlot(sce, group.by = "celltype", label = TRUE, repel = TRUE)

# 各分组细胞数/比例
library(gplots)
balloonplot(table(sce$orig.ident, sce$celltype))
prop.table(table(sce$orig.ident, sce$celltype), margin = 1)

saveRDS(sce, file.path(out_dir, "sce_annotated.rds"))


## ============================ 12. 上皮细胞亚群 ============================
# 【改】V5 中 subset 后直接重跑即可，无需 CreateSeuratObject 重建；
#      原来那两行不赋值的 GetAssayData(...) 会把整个矩阵打印到控制台，已删除
epi <- subset(sce, idents = "Epithelial cells")
epi <- DietSeurat(epi, layers = c("counts", "data"))
epi <- FindVariableFeatures(epi) |> ScaleData() |> RunPCA(verbose = FALSE)
ElbowPlot(epi, ndims = 50)

# 肿瘤上皮患者间异质性很强，整合可能抹掉真实差异；这里不整合（可两种都跑对比）
epi_red <- "pca"
# epi <- RunHarmony(epi, group.by.vars = "patient"); epi_red <- "harmony"
epi <- FindNeighbors(epi, reduction = epi_red, dims = 1:20) |>
  FindClusters(resolution = 0.2) |>
  RunUMAP(reduction = epi_red, dims = 1:20)
table(epi$seurat_clusters, epi$group)

(DimPlot(epi, label = TRUE) + DimPlot(epi, group.by = "orig.ident")) /
  DimPlot(epi, split.by = "group", label = TRUE)

saveRDS(epi, file.path(out_dir, "epi_clustered.rds"))


## ============================ 13. inferCNV 鉴定恶性细胞 ============================
library(infercnv)
cnv_dir <- file.path(out_dir, "infercnv")

# 【改】基因位置文件：去重后写出新文件再传给 inferCNV（原来去重了却传原文件）
gencode <- read_tsv(file.path(proj_dir, "hg38_gencode_v27.txt"),
                    col_names = c("gene", "chr", "start", "end"), show_col_types = FALSE) |>
  distinct(gene, .keep_all = TRUE)
gene_order_file <- file.path(out_dir, "gene_order_dedup.txt")
write_tsv(gencode, gene_order_file, col_names = FALSE)

counts_epi <- GetAssayData(epi, layer = "counts")          # 保持稀疏矩阵，节省内存
common_genes <- intersect(gencode$gene, rownames(counts_epi))

# 【改】参考组：原来把 130 个癌旁上皮拆成 7 个小组（每组可能只有几个细胞），
#      且组名手写易漏；这里合并成一个参考组 "normal_epi"
epi$cnv_group <- ifelse(epi$group == "normal", "normal_epi", paste0("tumor_", epi$seurat_clusters))
anno_file <- file.path(out_dir, "infercnv_annotation.txt")
write.table(data.frame(cell = colnames(epi), grp = epi$cnv_group), anno_file,
            sep = "\t", quote = FALSE, col.names = FALSE, row.names = FALSE)
# 也可以从 sce 中抽取免疫/基质细胞作为参考，参考细胞更多、更稳

infercnv_obj <- CreateInfercnvObject(raw_counts_matrix = counts_epi[common_genes, ],
                                     annotations_file  = anno_file,
                                     delim             = "\t",
                                     gene_order_file   = gene_order_file,
                                     ref_group_names   = "normal_epi",
                                     chr_exclude       = c("chrY", "chrM"))
infercnv_obj <- infercnv::run(infercnv_obj,
                              cutoff = 0.1,            # 10x 用 0.1
                              out_dir = cnv_dir,
                              cluster_by_groups = TRUE,
                              denoise = TRUE,
                              HMM = FALSE,             # 【改】HMM 是预测 CNV 状态，不是"去背景噪音"
                              num_threads = 10,
                              write_expr_matrix = TRUE)

# ---- CNV score（原方法一/方法二是同一算法，保留一种）----
read_cnv <- function(f) data.table::fread(f, data.table = FALSE) |> column_to_rownames("V1") |> as.matrix()
obs <- read_cnv(file.path(cnv_dir, "infercnv.observations.txt"))
ref <- read_cnv(file.path(cnv_dir, "infercnv.references.txt"))
cnv_mat <- cbind(obs, ref)                       # 【改】参考细胞一起打分，才有对照

# 每个基因跨细胞标准化 -> 整体缩放到 [-1,1] -> 每个细胞求平方和
cnv_scaled <- scales::rescale(t(scale(t(cnv_mat))), to = c(-1, 1))
cnv_df <- tibble(cell = colnames(cnv_scaled), cnv_score = colSums(cnv_scaled^2))
# 【改】用细胞名匹配，而不是假设两个表行顺序一致
cnv_df$cnv_group <- epi$cnv_group[match(cnv_df$cell, colnames(epi))]
epi$cnv_score <- cnv_df$cnv_score[match(colnames(epi), cnv_df$cell)]

ggplot(cnv_df, aes(reorder(cnv_group, cnv_score, median), cnv_score, fill = cnv_group)) +
  geom_violin(scale = "width") + geom_boxplot(width = 0.1, outlier.shape = NA, fill = "white") +
  theme_classic(base_size = 14) + labs(x = NULL, y = "CNV score") +
  theme(legend.position = "none", axis.text.x = element_text(angle = 45, hjust = 1))
FeaturePlot(epi, "cnv_score")
# 注意：细胞层面做 stat_compare_means，P 值会被成千上万的细胞数"放大"，不建议作为显著性证据


## ============================ 14. 上皮亚群注释 ============================
Idents(epi) <- "seurat_clusters"
epi_markers <- FindAllMarkers(epi, only.pos = TRUE, logfc.threshold = 0.25, min.pct = 0.25) |>
  filter(p_val_adj < 0.05)                       # 【改】原来用未校正的 p_val
top10 <- epi_markers |> group_by(cluster) |> slice_max(avg_log2FC, n = 10)   # 【改】top_n 已弃用
write_csv(top10, file.path(out_dir, "Epi_markers_top10.csv"))

lung_epi_markers <- c("SFTPC", "SFTPA1", "SFTPD", "NAPSA",   # AT2
                      "AGER", "RTKN2",                       # AT1
                      "FOXJ1", "CAPS", "TPPP3",              # Ciliated
                      "KRT5", "KRT15", "KRT17", "S100A2",    # Basal
                      "SCGB1A1", "SCGB3A1")                  # Club
DotPlot(epi, features = lung_epi_markers) + coord_flip()
DotPlot(epi, features = main_markers) + coord_flip()          # 检查是否混入其他大类

# 恶性判定应结合 CNV score（tumor 来源 + CNV 高）与 marker，而不是只看样本来源
# cluster 编号按自己结果修改
epi <- annotate_clusters(epi, "seurat_clusters", new_col = "celltype_epi", mapping = list(
  Cancer1 = 0, Cancer2 = 1, Cancer3 = 2, Cancer4 = 3,
  Basal = 4, Club = 5, Ciliated = 6,
  "Epi/Immune mix" = 7,                          # 【改】原拼写 'sceune/Eip mix'
  AT2 = 8
))
Idents(epi) <- "celltype_epi"
DimPlot(epi, label = TRUE)
saveRDS(epi, file.path(out_dir, "epi_annotated.rds"))


## ============================ 15. CytoTRACE（可选）============================
# library(CytoTRACE)
# exp1 <- as.matrix(GetAssayData(epi, layer = "counts"))
# exp1 <- exp1[rowSums(exp1 > 0) >= 5, ]
# res_cyto <- CytoTRACE(exp1, ncores = 4)
# phenot <- setNames(as.character(epi$celltype_epi), colnames(epi))   # 【改】原来注释说是细胞类型，实际传的是 group
# plotCytoTRACE(res_cyto, phenotype = phenot, emb = Embeddings(epi, "umap"),
#               outputDir = file.path(out_dir, "CytoTRACE/"))
# epi$cytotrace <- res_cyto$CytoTRACE[colnames(epi)]   # 可作为拟时序起点的依据


## ============================ 16. 通路评分 ============================
score_dir <- file.path(out_dir, "scoring")
dir.create(score_dir, showWarnings = FALSE)       # 【改】不再 setwd 进子目录（原 17/19 步嵌套 setwd 会找不到文件）

hallmark <- get_msig("H")
hallmark_list <- split(hallmark$gene_symbol, hallmark$gs_name) |> lapply(unique)
# 【改】原来 names(GeneSets) <- unique(term) 会与 split 后的顺序不一致，导致通路名错位，已删除

# ---- 16.1 GSVA / ssGSEA（基于细胞类型平均表达）----
library(GSVA)
avg <- AverageExpression(epi, group.by = "celltype_epi", assays = "RNA", layer = "data")$RNA  # 【改】slot -> layer
avg <- as.matrix(avg[rowSums(avg) > 0, ])
# 【改】只有 ~9 列(细胞类型)时 GSVA 的核密度估计不可靠，ssGSEA 更合适（单样本方法）
# 【改】GeneSetCollection 原来把基因 symbol 标成 EntrezIdentifier，没必要，直接传 list 即可
if (packageVersion("GSVA") >= "1.50.0") {
  gsva_res <- gsva(ssgseaParam(avg, hallmark_list))
} else {
  gsva_res <- gsva(avg, hallmark_list, method = "ssgsea")
}
write.csv(gsva_res, file.path(score_dir, "ssgsea_hallmark_by_celltype.csv"))
# 【改】pheatmap 不是 ggplot，ggsave 保存不到它，要用 filename 参数
pheatmap::pheatmap(gsva_res, scale = "row", angle_col = "45",
                   color = colorRampPalette(c("navy", "white", "firebrick3"))(50),
                   filename = file.path(score_dir, "ssgsea_hallmark_heatmap.pdf"), width = 8, height = 10)

# 自定义 gmt：在 gmt 文本中按"通路名<TAB>描述(可写NA)<TAB>基因1<TAB>基因2..."编辑后：
# my_sets <- clusterProfiler::read.gmt("my.gmt"); my_sets <- split(my_sets$gene, my_sets$term)
# 【改】原脚本这段说明文字没有加 #，整段 source 时会直接报语法错误

# ---- 16.2 AddModuleScore（每个细胞）----
# 【改】统一前缀命名，再改回通路名，避免 "HALLMARK_P53_PATHWAY37" 这种依赖序号的列名
epi <- AddModuleScore(epi, features = hallmark_list, name = "HM")
hm_cols <- paste0("HM", seq_along(hallmark_list))
colnames(epi@meta.data)[match(hm_cols, colnames(epi@meta.data))] <- names(hallmark_list)
DotPlot(epi, features = c("HALLMARK_TNFA_SIGNALING_VIA_NFKB", "HALLMARK_P53_PATHWAY",
                          "HALLMARK_EPITHELIAL_MESENCHYMAL_TRANSITION", "HALLMARK_G2M_CHECKPOINT")) +
  coord_flip()

# 自定义基因集：直接加到 epi 上，不再复制出 proliferation_sce / migration_sce 两个对象
# 【改】原增殖基因里 IGF1、ITGB2(白细胞整合素)等并非增殖标志；以下为常用增殖/EMT 基因，可按文献替换
custom_sets <- list(
  proliferation = c("MKI67", "TOP2A", "PCNA", "MCM2", "CCNB1", "CDK1"),
  migration     = c("VIM", "SNAI1", "SNAI2", "ZEB1", "MMP9", "FN1")
)
epi <- AddModuleScore(epi, features = custom_sets, name = "CS")
epi$proliferation <- epi$CS1; epi$migration <- epi$CS2; epi$CS1 <- NULL; epi$CS2 <- NULL
VlnPlot(epi, features = c("proliferation", "migration"), pt.size = 0)
FeaturePlot(epi, features = "migration", split.by = "group") &
  scale_color_gradientn(colours = c("#333366", "#6666FF", "#CC3333", "#FFCC33"))

# ---- 16.3 AUCell ----
library(AUCell)
# 【改】原脚本用 C7(血液疫苗应答基因集)随意按序号挑几个给肺上皮打分，没有生物学意义；
#      用 FindAllMarkers 的 top1000 给同一批细胞打分属于循环论证。这里改用 Hallmark 中感兴趣的通路
aucell_sets <- hallmark_list[c("HALLMARK_HYPOXIA", "HALLMARK_TGF_BETA_SIGNALING",
                               "HALLMARK_IL6_JAK_STAT3_SIGNALING", "HALLMARK_G2M_CHECKPOINT",
                               "HALLMARK_P53_PATHWAY", "HALLMARK_MYC_TARGETS_V1")]
rankings <- AUCell_buildRankings(GetAssayData(epi, layer = "data"), plotStats = FALSE)
cells_auc <- AUCell_calcAUC(aucell_sets, rankings,
                            aucMaxRank = ceiling(nrow(rankings) * 0.05))   # 【改】是"基因数"的 5%，不是细胞数
auc_mat <- getAUC(cells_auc)
for (gs in rownames(auc_mat)) epi[[paste0("AUC_", gs)]] <- auc_mat[gs, colnames(epi)]

pdf(file.path(score_dir, "AUCell_thresholds.pdf"), width = 10, height = 8)
par(mfrow = c(2, 3))
assign_res <- AUCell_exploreThresholds(cells_auc, plotHist = TRUE, assign = TRUE)
dev.off()
FeaturePlot(epi, features = paste0("AUC_", rownames(auc_mat))[1:4], ncol = 2) &
  viridis::scale_color_viridis(option = "A")

saveRDS(epi, file.path(out_dir, "epi_scored.rds"))


## ============================ 17. monocle3 拟时序 ============================
library(monocle3)
cancer <- subset(epi, idents = c("Cancer1", "Cancer2", "Cancer4"))   # 为何排除 Cancer3 需要有理由

cds <- new_cell_data_set(GetAssayData(cancer, layer = "counts"),     # 【改】slot -> layer
                         cell_metadata = cancer@meta.data,
                         gene_metadata = data.frame(gene_short_name = rownames(cancer),
                                                    row.names = rownames(cancer)))
cds <- preprocess_cds(cds, num_dim = 50)
cds <- reduce_dimension(cds, preprocess_method = "PCA")
# 用 Seurat 的 UMAP 替换
cds@int_colData$reducedDims$UMAP <- Embeddings(cancer, "umap")[colnames(cds), ]
# 【改】原来 cluster_cells / learn_graph 各跑了两次，只保留最终使用的一次
cds <- cluster_cells(cds, reduction_method = "UMAP")
cds <- learn_graph(cds, learn_graph_control = list(minimal_branch_len = 80))

# 【改】交互式 order_cells() 与函数推断二选一；起点应有生物学依据（如 CytoTRACE 最高、CNV 最低的群），
#      不要默认 Cancer1
get_root <- function(cds, col, value) {
  cell_ids <- which(colData(cds)[[col]] == value)
  closest  <- cds@principal_graph_aux[["UMAP"]]$pr_graph_cell_proj_closest_vertex
  closest  <- as.matrix(closest[colnames(cds), ])
  igraph::V(principal_graph(cds)[["UMAP"]])$name[
    as.numeric(names(which.max(table(closest[cell_ids, ]))))]
}
cds <- order_cells(cds, root_pr_nodes = get_root(cds, "celltype_epi", "Cancer1"))

plot_cells(cds, color_cells_by = "celltype_epi", label_groups_by_cluster = FALSE,
           label_leaves = FALSE, label_branch_points = FALSE, cell_size = 0.5) +
plot_cells(cds, color_cells_by = "pseudotime", label_cell_groups = FALSE,
           label_leaves = FALSE, label_branch_points = FALSE, cell_size = 0.5)

traj_genes <- graph_test(cds, neighbor_graph = "principal_graph", cores = 4)
write.csv(traj_genes, file.path(out_dir, "monocle3_graph_test.csv"))
sig_ids <- rownames(subset(traj_genes, q_value < 0.01))
gene_modules <- find_gene_modules(cds[sig_ids, ], resolution = 10^seq(-6, -1))
agg_mat <- aggregate_gene_expression(cds, gene_modules,
                                     tibble(cell = colnames(cds), cell_group = colData(cds)$celltype_epi))
rownames(agg_mat) <- paste0("Module", rownames(agg_mat))
pheatmap::pheatmap(agg_mat, scale = "column", clustering_method = "ward.D2")

top_genes <- traj_genes |> filter(q_value < 0.01) |> slice_max(morans_I, n = 4) |> pull(gene_short_name)
plot_genes_in_pseudotime(cds[top_genes, ], color_cells_by = "celltype_epi", min_expr = 0.5, ncol = 2)


## ============================ 18. 伪 bulk 差异分析（Tumor vs Normal）============================
# 【改】原注释掉的这段代码本身无法运行（phe、pMT 未定义，"ct = do.cal_list = ..." 是残缺代码），重写如下。
# 注意：每组仅 2 个样本，统计效力很低，结果只宜作探索。
library(DESeq2)
immune <- subset(sce, subset = celltype == "Immune cells")
pb <- AggregateExpression(immune, assays = "RNA", group.by = "orig.ident", return.seurat = FALSE)$RNA
col_data <- data.frame(sample = colnames(pb)) |>
  mutate(group = factor(ifelse(str_detect(sample, "N$"), "normal", "tumor"), levels = c("normal", "tumor")),
         patient = str_remove(sample, "[NT]$"))
dds <- DESeqDataSetFromMatrix(round(as.matrix(pb)), colData = col_data, design = ~ patient + group)  # 配对设计
dds <- dds[rowSums(counts(dds) >= 10) >= 2, ]
dds <- DESeq(dds)
deg <- results(dds, contrast = c("group", "tumor", "normal")) |> as.data.frame() |> arrange(padj)
write.csv(deg, file.path(out_dir, "pseudobulk_Immune_tumor_vs_normal.csv"))

sessionInfo()

# StuEvaluat R analysis backbone -------------------------------------------------
# 1. All heavy lifting (statistics + visualization) stays in R.
# 2. The script exposes clear functions so Python/CLI jobs can call it.
# 3. CLI options allow overriding file paths at runtime.

packages <- c(
  'readxl','magrittr','LorMe','randomForest','ggtree','reshape2','ggplot2',
  'dplyr','tidyr','readr','purrr','tibble','stringr','forcats','ggsci',
  'ggridges','RColorBrewer','pheatmap','patchwork','ggpubr','zyzPackage',
  'cowplot','ggrepel','networkD3','sankeyD3','showtext','yaml','jsonlite',
  'optparse','scales'
)

load_required_packages <- function(pkg_vec) {
  missing_pkg <- pkg_vec[!sapply(pkg_vec, requireNamespace, quietly = TRUE)]
  if (length(missing_pkg) > 0) {
    stop(sprintf('Missing packages: %s', paste(missing_pkg, collapse = ', ')))
  }
  invisible(lapply(pkg_vec, function(pkg) {
    suppressPackageStartupMessages(library(pkg, character.only = TRUE))
  }))
}

load_required_packages(packages)
library(showtext)
showtext_auto()

`%||%` <- function(x, y) {
  if (is.null(x)) y else x
}

# ---------------------------------------------------------------------------- --
# Configuration helpers --------------------------------------------------------
# ---------------------------------------------------------------------------- --
default_config <- list(
  input = list(
    chinese = '01.rawdata/2024二年级录分表-chinese.xlsx',
    math    = '01.rawdata/2025二年级录分表-math.xlsx'
  ),
  output = list(
    figures_dir = '03.figure',
    tables_dir  = '04.table',
    cache_dir   = '02.datasave'
  ),
  plots = list(
    class_mean      = 'M_AllScore.pdf',
    distribution    = 'M_ClassDistribution.pdf',
    rate_compare    = 'M_优分率与普分率.pdf',
    level_pie       = '学生分布图.pdf',
    correlation     = 'M_SubjectCorrelation.pdf'
  ),
  tables = list(
    class_summary   = 'class_summary.csv',
    gender_summary  = 'gender_summary.csv',
    class_desc      = 'class_desc.csv',
    excellent_rate  = 'excellent_rate.csv',
    normal_rate     = 'normal_rate.csv',
    level_pie       = 'level_distribution.csv',
    math_focus      = 'math_focus_students.csv',
    bias_rank       = 'subject_bias_rank.csv',
    suggestions     = 'suggestions.csv'
  )
)

ensure_dirs <- function(paths) {
  purrr::walk(paths, function(path) {
    if (!dir.exists(path)) {
      dir.create(path, recursive = TRUE, showWarnings = FALSE)
    }
  })
}

parse_cli_args <- function() {
  option_list <- list(
    optparse::make_option('--config', type = 'character', default = 'rlib/analysis_config.yml'),
    optparse::make_option('--chinese', type = 'character', default = NULL),
    optparse::make_option('--math', type = 'character', default = NULL),
    optparse::make_option('--figures-dir', type = 'character', default = NULL),
    optparse::make_option('--tables-dir', type = 'character', default = NULL),
    optparse::make_option('--cache-dir', type = 'character', default = NULL)
  )
  optparse::parse_args(optparse::OptionParser(option_list = option_list))
}

load_yaml_config <- function(path) {
  if (!file.exists(path)) {
    warning(sprintf('Config file %s not found, falling back to defaults.', path))
    return(default_config)
  }
  yaml::read_yaml(path)
}

resolve_config <- function(args) {
  cfg <- default_config
  if (!is.null(args$config)) {
    cfg <- utils::modifyList(cfg, load_yaml_config(args$config))
  }
  if (!is.null(args$chinese)) cfg$input$chinese <- args$chinese
  if (!is.null(args$math))    cfg$input$math    <- args$math
  if (!is.null(args$figures_dir)) cfg$output$figures_dir <- args$figures_dir
  if (!is.null(args$tables_dir))  cfg$output$tables_dir  <- args$tables_dir
  if (!is.null(args$cache_dir))   cfg$output$cache_dir   <- args$cache_dir
  cfg
}

save_metadata <- function(meta, cache_dir) {
  ensure_dirs(cache_dir)
  meta_path <- file.path(cache_dir, 'analysis_metadata.json')
  jsonlite::write_json(meta, path = meta_path, pretty = TRUE, auto_unbox = TRUE)
  invisible(meta_path)
}

# ---------------------------------------------------------------------------- --
# Data wrangling helpers -------------------------------------------------------
# ---------------------------------------------------------------------------- --
load_grade_data <- function(chinese_path, math_path) {
  df_chinese <- readxl::read_xlsx(chinese_path)
  df_math    <- readxl::read_xlsx(math_path)

  clean_df <- function(df) {
    if (!'班级' %in% names(df)) {
      stop('输入数据缺少“班级”列，无法继续分析。请检查 Excel 表头。')
    }
    out <- df %>% dplyr::filter(!stringr::str_detect(.data$班级, '平均值'))
    if ('备注' %in% names(out)) {
      out <- out %>%
        dplyr::filter(!stringr::str_detect(dplyr::coalesce(.data$备注, ''), '特殊|休|借读'))
    }
    out
  }

  df_chinese <- clean_df(df_chinese)
  df_math    <- clean_df(df_math)

  df_merged <- dplyr::left_join(
    df_chinese,
    df_math,
    dplyr::join_by(总序号, 序号, 班级, 姓名, 性别, 学号)
  )

  df_merged <- df_merged %>% dplyr::select(1:7, 11, 9)
  colnames(df_merged)[7] <- '语文'

  df_merged$语文[stringr::str_detect(df_merged$语文, '缺')] <- NA
  df_merged$数学[stringr::str_detect(df_merged$数学, '缺')] <- NA

  df_raw <- df_merged[, 3:8]
  df_raw$语文 <- as.numeric(df_raw$语文)
  df_raw$数学 <- as.numeric(df_raw$数学)
  df_raw
}

prepare_score_frame <- function(df_raw) {
  df_raw %>%
    dplyr::rename(
      class      = 班级,
      name       = 姓名,
      gender     = 性别,
      student_id = 学号,
      chinese    = 语文,
      math       = 数学
    ) %>%
    dplyr::mutate(
      gender = factor(gender),
      class  = factor(class),
      total  = (chinese + math) / 2,
      chinese_excellent = chinese >= 95,
      math_excellent    = math    >= 95,
      chinese_pass      = chinese >= 60,
      math_pass         = math    >= 60
    )
}

long_format_scores <- function(df) {
  df %>%
    tidyr::pivot_longer(
      cols = c(chinese, math, total),
      names_to  = 'subject',
      values_to = 'score'
    ) %>%
    dplyr::mutate(
      subject = factor(
        subject,
        levels = c('chinese', 'math', 'total'),
        labels = c('语文', '数学', '总分')
      )
    )
}

class_mean_scores <- function(df) {
  df %>%
    dplyr::group_by(class) %>%
    dplyr::summarise(
      mean_chinese = mean(chinese, na.rm = TRUE),
      mean_math    = mean(math,    na.rm = TRUE),
      mean_total   = mean(total,   na.rm = TRUE),
      .groups = 'drop'
    )
}

grade_mean_scores <- function(df) {
  df %>%
    dplyr::summarise(
      mean_chinese_all = mean(chinese, na.rm = TRUE),
      mean_math_all    = mean(math,    na.rm = TRUE),
      mean_total_all   = mean(total,   na.rm = TRUE)
    )
}

class_desc_stats <- function(df) {
  df %>%
    dplyr::group_by(class) %>%
    dplyr::summarise(
      n_chinese = sum(!is.na(chinese)),
      n_math    = sum(!is.na(math)),
      n_total   = sum(!is.na(total)),
      mean_chi  = mean(chinese, na.rm = TRUE),
      sd_chi    = sd(chinese, na.rm = TRUE),
      mean_math = mean(math, na.rm = TRUE),
      sd_math   = sd(math, na.rm = TRUE),
      mean_total = mean(total, na.rm = TRUE),
      sd_total   = sd(total, na.rm = TRUE),
      .groups = 'drop'
    )
}

excellent_rate_table <- function(df_long) {
  df_long %>%
    dplyr::filter(subject %in% c('语文', '数学')) %>%
    dplyr::group_by(class, subject) %>%
    dplyr::summarise(
      n = sum(!is.na(score)),
      n_excellent = sum(score >= 95, na.rm = TRUE),
      rate_excellent = dplyr::if_else(n > 0, n_excellent / n, NA_real_),
      .groups = 'drop'
    )
}

normal_rate_table <- function(df_long) {
  df_long %>%
    dplyr::filter(subject %in% c('语文', '数学')) %>%
    dplyr::group_by(class, subject) %>%
    dplyr::summarise(
      n = sum(!is.na(score)),
      n_normal = sum(score <= 80, na.rm = TRUE),
      rate_normal = dplyr::if_else(n > 0, n_normal / n, NA_real_),
      .groups = 'drop'
    )
}

level_distribution <- function(df) {
  df %>%
    dplyr::mutate(avg_score = (chinese + math) / 2) %>%
    dplyr::filter(!is.na(avg_score)) %>%
    dplyr::mutate(
      level = dplyr::case_when(
        avg_score >= 95 ~ '优秀生（≥95）',
        avg_score >= 80 ~ '普通生（80–95）',
        avg_score >= 60 ~ '待优生（60–80）',
        TRUE            ~ '危险生（<60）'
      )
    ) %>%
    dplyr::count(class, level, name = 'n') %>%
    dplyr::group_by(class) %>%
    dplyr::mutate(prop = n / sum(n)) %>%
    dplyr::ungroup()
}

subject_bias_rank <- function(df) {
  model <- stats::lm(math ~ chinese, data = df)
  df %>%
    dplyr::mutate(
      math_pred = stats::predict(model, newdata = df),
      residual  = math - math_pred
    ) %>%
    dplyr::arrange(residual)
}

math_focus_students <- function(df, lower = 85, upper = 95) {
  df %>%
    dplyr::filter(!is.na(math), math >= lower, math < upper) %>%
    dplyr::arrange(class, desc(math))
}

class_summary_table <- function(df) {
  df %>%
    dplyr::group_by(class) %>%
    dplyr::summarise(
      n              = dplyr::n(),
      mean_chi       = mean(chinese, na.rm = TRUE),
      mean_math      = mean(math,    na.rm = TRUE),
      mean_total     = mean(total,   na.rm = TRUE),
      chi_excellent_rate  = mean(chinese_excellent, na.rm = TRUE),
      math_excellent_rate = mean(math_excellent,    na.rm = TRUE),
      chi_pass_rate       = mean(chinese_pass,      na.rm = TRUE),
      math_pass_rate      = mean(math_pass,         na.rm = TRUE),
      .groups = 'drop'
    )
}

gender_summary_table <- function(df) {
  df %>%
    dplyr::group_by(gender) %>%
    dplyr::summarise(
      n          = dplyr::n(),
      mean_chi   = mean(chinese, na.rm = TRUE),
      mean_math  = mean(math,    na.rm = TRUE),
      mean_total = mean(total,   na.rm = TRUE),
      chi_excellent_rate  = mean(chinese_excellent, na.rm = TRUE),
      math_excellent_rate = mean(math_excellent,    na.rm = TRUE),
      .groups = 'drop'
    )
}

build_class_suggestions <- function(class_summary) {
  class_summary %>%
    dplyr::mutate(
      class = as.character(class),
      chinese_priority = dplyr::case_when(
        mean_chi >= 95 ~ '保持拔尖语文梯队，强化阅读拓展',
        mean_chi >= 85 ~ '巩固基础与写作表达，冲刺优分',
        mean_chi >= 75 ~ '加强阅读理解与字词积累，稳住及格率',
        TRUE           ~ '聚焦低分学生个别化辅导'
      ),
      math_priority = dplyr::case_when(
        mean_math >= 95 ~ '继续高阶思维训练，保持高分层稳定',
        mean_math >= 85 ~ '查漏补缺计算与应用题，争取全员优良',
        mean_math >= 75 ~ '夯实计算与几何概念，防止掉队',
        TRUE            ~ '重点补差计算基础与阅读理解题'
      ),
      suggestion = paste('语文：', chinese_priority, '；数学：', math_priority)
    ) %>%
    dplyr::select(class, suggestion, chinese_priority, math_priority,
                  mean_chi, mean_math, mean_total)
}

# ---------------------------------------------------------------------------- --
# Visualization helpers --------------------------------------------------------
# ---------------------------------------------------------------------------- --
generate_class_score_plots <- function(class_mean, grade_mean, output_path) {
  x_mid <- (nrow(class_mean) + 1) / 2

  build_plot <- function(y_col, fill, ylabel, grade_mean_value) {
    ggplot2::ggplot(class_mean, ggplot2::aes(x = class, y = .data[[y_col]])) +
      ggplot2::geom_col(fill = fill) +
      ggplot2::geom_hline(yintercept = grade_mean_value, linetype = 'dashed', colour = 'red') +
      ggplot2::annotate(
        geom = 'text',
        x = x_mid,
        y = grade_mean_value,
        label = sprintf('年级均值 = %.1f', grade_mean_value),
        vjust = 4,
        size  = 4
      ) +
      ggplot2::geom_text(
        data = dplyr::filter(class_mean, .data[[y_col]] < grade_mean_value),
        ggplot2::aes(label = round(.data[[y_col]], 1)),
        vjust = -0.3,
        colour = 'black',
        size = 3
      ) +
      ggplot2::labs(x = '班级', y = ylabel, title = sprintf('各班%s平均分（低于年级均值标注）', ylabel)) +
      theme_jgfbw()
  }

  p_chinese <- build_plot('mean_chinese', '#FFBE7A', '语文', grade_mean$mean_chinese_all)
  p_math    <- build_plot('mean_math',    '#82B0D2', '数学', grade_mean$mean_math_all)
  p_total   <- build_plot('mean_total',   '#BEB8DC', '总分', grade_mean$mean_total_all)

  composed <- (p_chinese / p_math / p_total) &
    ggplot2::theme(axis.text.x = ggplot2::element_text(angle = 90, hjust = 1, vjust = 0.5))

  ggplot2::ggsave(output_path, composed, width = 12, height = 10)
}

generate_distribution_plot <- function(df_long, output_path) {
  p <- ggplot2::ggplot(df_long, ggplot2::aes(x = class, y = score)) +
    ggplot2::geom_boxplot(width = 0.4, outlier.shape = NA) +
    ggplot2::geom_jitter(width = 0.1, alpha = 0.6) +
    ggplot2::geom_hline(yintercept = 95, linetype = 'dashed', colour = 'green') +
    ggplot2::geom_hline(yintercept = 80, linetype = 'dashed', colour = 'blue') +
    ggplot2::geom_hline(yintercept = 60, linetype = 'dashed', colour = 'red') +
    ggplot2::facet_wrap(~ subject, nrow = 3, scales = 'free_x') +
    ggplot2::labs(x = '班级', y = '分数', title = '不同班级各科成绩分布') +
    theme_jgfbw()

  ggplot2::ggsave(output_path, p, width = 10, height = 12)
}

generate_rate_plot <- function(rate_df, value_col, ylabel, title, output_path) {
  fill_values <- c('语文' = '#FFBE7A', '数学' = '#82B0D2')
  p <- ggplot2::ggplot(rate_df, ggplot2::aes(x = class, y = .data[[value_col]], fill = subject)) +
    ggplot2::geom_col(position = ggplot2::position_dodge(width = 0.7)) +
    ggplot2::coord_flip() +
    ggplot2::scale_y_continuous(labels = scales::percent_format(accuracy = 1)) +
    ggplot2::scale_fill_manual(values = fill_values) +
    ggplot2::labs(x = '班级', y = ylabel, title = title) +
    theme_jgf()

  ggplot2::ggsave(output_path, p, width = 8, height = 8)
}

plot_level_distribution <- function(pie_df, output_path) {
  level_colors <- c(
    '优秀生（≥95）'   = '#4DAF4A',
    '普通生（80–95）' = '#377EB8',
    '待优生（60–80）' = '#FFBE7A',
    '危险生（<60）'   = '#E41A1C'
  )

  p <- ggplot2::ggplot(pie_df, ggplot2::aes(x = '', y = prop, fill = level)) +
    ggplot2::geom_col(width = 1, colour = 'white') +
    ggplot2::coord_polar(theta = 'y') +
    ggplot2::facet_wrap(~ class) +
    ggplot2::geom_text(
      ggplot2::aes(label = scales::percent(prop, accuracy = 1)),
      position = ggplot2::position_stack(vjust = 0.5), size = 3
    ) +
    ggplot2::scale_fill_manual(values = level_colors) +
    ggplot2::labs(fill = '学生层级', title = '各班综合平均分层级构成（语文+数学）') +
    theme_jgfbw() +
    ggplot2::theme(
      axis.title = ggplot2::element_blank(),
      axis.text  = ggplot2::element_blank(),
      axis.ticks = ggplot2::element_blank(),
      panel.grid = ggplot2::element_blank()
    )

  ggplot2::ggsave(output_path, p, width = 10, height = 8, dpi = 300)
}

plot_subject_correlation <- function(df, output_path) {
  p <- ggplot2::ggplot(df, ggplot2::aes(x = chinese, y = math)) +
    ggplot2::geom_point(size = 2) +
    ggplot2::geom_smooth(method = 'lm', se = FALSE) +
    ggplot2::labs(x = '语文成绩', y = '数学成绩', title = '语文与数学成绩相关性（按班级区分）') +
    ggpubr::stat_cor(method = 'pearson') +
    theme_jgf()

  ggplot2::ggsave(output_path, p, width = 8, height = 6)
}

# ---------------------------------------------------------------------------- --
# Output helpers ---------------------------------------------------------------
# ---------------------------------------------------------------------------- --
resolve_output <- function(dir, filename, default) {
  file.path(dir, filename %||% default)
}

write_table <- function(df, path) {
  readr::write_csv(df, path)
}

run_analysis <- function(config) {
  ensure_dirs(c(config$output$figures_dir, config$output$tables_dir, config$output$cache_dir))

  df_raw <- load_grade_data(config$input$chinese, config$input$math)
  if (nrow(df_raw) == 0) {
    stop('No valid rows after filtering input files. Check data sources.')
  }

  df <- prepare_score_frame(df_raw)
  df_long <- long_format_scores(df)

  class_mean <- class_mean_scores(df)
  grade_mean <- grade_mean_scores(df)
  class_order <- class_mean %>% dplyr::arrange(dplyr::desc(mean_total)) %>% dplyr::pull(class)
  df_long$class <- factor(df_long$class, levels = class_order)
  class_mean$class <- factor(class_mean$class, levels = class_order)

  class_desc <- class_desc_stats(df)
  excellent_rate <- excellent_rate_table(df_long) %>% dplyr::mutate(class = factor(class, levels = class_order))
  normal_rate    <- normal_rate_table(df_long) %>% dplyr::mutate(class = factor(class, levels = class_order))
  pie_df         <- level_distribution(df)
  pie_df$class   <- factor(pie_df$class, levels = class_order)
  bias_rank      <- subject_bias_rank(df)
  math_focus     <- math_focus_students(df)
  class_summary  <- class_summary_table(df)
  gender_summary <- gender_summary_table(df)
  suggestions    <- build_class_suggestions(class_summary)

  # Visuals ------------------------------------------------------------------
  generate_class_score_plots(class_mean, grade_mean,
                             resolve_output(config$output$figures_dir, config$plots$class_mean, 'M_AllScore.pdf'))
  generate_distribution_plot(df_long, resolve_output(config$output$figures_dir, config$plots$distribution, 'M_ClassDistribution.pdf'))
  generate_rate_plot(excellent_rate, 'rate_excellent', '优分率（≥95分）', '不同班级语文/数学优分率比较',
                     resolve_output(config$output$figures_dir, config$plots$rate_compare, 'M_优分率与普分率.pdf'))
  generate_rate_plot(normal_rate, 'rate_normal', '<=80分学生占比', '不同班级语文/数学待提升学生比例',
                     resolve_output(config$output$figures_dir, paste0('Normal_', config$plots$rate_compare), 'M_待优生比例.pdf'))
  plot_level_distribution(pie_df, resolve_output(config$output$figures_dir, config$plots$level_pie, '学生分布图.pdf'))
  plot_subject_correlation(df, resolve_output(config$output$figures_dir, config$plots$correlation, 'M_SubjectCorrelation.pdf'))

  # Tables -------------------------------------------------------------------
  table_paths <- list(
    class_summary  = resolve_output(config$output$tables_dir, config$tables$class_summary, 'class_summary.csv'),
    gender_summary = resolve_output(config$output$tables_dir, config$tables$gender_summary, 'gender_summary.csv'),
    class_desc     = resolve_output(config$output$tables_dir, config$tables$class_desc, 'class_desc.csv'),
    excellent_rate = resolve_output(config$output$tables_dir, config$tables$excellent_rate, 'excellent_rate.csv'),
    normal_rate    = resolve_output(config$output$tables_dir, config$tables$normal_rate, 'normal_rate.csv'),
    level_pie      = resolve_output(config$output$tables_dir, config$tables$level_pie, 'level_distribution.csv'),
    math_focus     = resolve_output(config$output$tables_dir, config$tables$math_focus, 'math_focus_students.csv'),
    bias_rank      = resolve_output(config$output$tables_dir, config$tables$bias_rank, 'subject_bias_rank.csv'),
    suggestions    = resolve_output(config$output$tables_dir, config$tables$suggestions, 'suggestions.csv')
  )

  tables_to_write <- list(
    class_summary  = class_summary,
    gender_summary = gender_summary,
    class_desc     = class_desc,
    excellent_rate = excellent_rate,
    normal_rate    = normal_rate,
    level_pie      = pie_df,
    math_focus     = math_focus,
    bias_rank      = bias_rank,
    suggestions    = suggestions
  )

  purrr::iwalk(tables_to_write, function(df_tbl, name_tbl) {
    write_table(df_tbl, table_paths[[name_tbl]])
  })

  figure_outputs <- purrr::imap_chr(config$plots, function(filename, plot_name) {
    default_name <- switch(plot_name,
                           class_mean   = 'M_AllScore.pdf',
                           distribution = 'M_ClassDistribution.pdf',
                           rate_compare = 'M_优分率与普分率.pdf',
                           level_pie    = '学生分布图.pdf',
                           correlation  = 'M_SubjectCorrelation.pdf',
                           paste0(plot_name, '.pdf'))
    resolve_output(config$output$figures_dir, filename, default_name)
  })

  metadata <- list(
    generated_at = as.character(Sys.time()),
    inputs = config$input,
    outputs = list(
      figures = figure_outputs,
      tables  = table_paths
    )
  )
  save_metadata(metadata, config$output$cache_dir)
  metadata
}

# ---------------------------------------------------------------------------- --
# Entrypoint ------------------------------------------------------------------
# ---------------------------------------------------------------------------- --
run_cli <- function() {
  args <- parse_cli_args()
  cfg  <- resolve_config(args)
  run_analysis(cfg)
}

if (sys.nframe() == 0) {
  run_cli()
}

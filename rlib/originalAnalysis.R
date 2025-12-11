package <- c('readxl','magrittr','LorMe','randomForest',
             'ggtree','reshape2','ggplot2','dplyr','tidyr',
             'readr','purrr','tibble','stringr','forcats',
             'ggplot2','ggsci','ggridges','RColorBrewer','pheatmap',
             'patchwork','ggpubr','zyzPackage','cowplot','ggrepel','networkD3','sankeyD3')

lapply(package, function(x){library(x, character.only = T)}) 
library(showtext)
showtext_auto()  # 让所有图形设备都走 showtext


# 从优分率（按照95分为标准），及格率（60分）等方面分析，从整个2年级层面分析班级之间差距
# 具体指标包括：
# 1. 多个班级成绩分布
# 2. 总成绩班级排名
# 3. 不同班级的优分率排名
# 4. 不同班级的及格率排名
# 5. 每个孩子语文和数学成绩之间的相关性分析
# 6. 不同性别孩子的语文和数学成绩之间的是否存在显著差异
# 7. 并生成一些统计表，最终根据数据对班级提优补差
# 
# 整体利用ggplot2的逻辑进行绘制，并可以再具体生成一些统计比哦啊，ggplot的theme使用theme_jgf() 
# 
# 
# 提出建议，还有班级的分析如果可以更好，文字+图标直观呈现成绩分布情况，
# df_raw <- readxl::read_xlsx(path = "01.rawdata/二年级语文数学.xlsx")
# df_raw$语文 <- as.numeric(df_raw$语文)
# df_raw$数学 <- as.numeric(df_raw$数学)


df1 <- readxl::read_xlsx(path = "01.rawdata/2024二年级录分表-chinese.xlsx")
df2 <- readxl::read_xlsx(path = "01.rawdata/2025二年级录分表-math.xlsx")

df1 <- df1[!grepl(pattern = "平均值",x = df1$班级),]
df2 <- df2[!grepl(pattern = "平均值",x = df2$班级),]
df3 <- left_join(df1,df2,join_by(总序号, 序号, 班级, 姓名, 性别, 学号))
df3 <-df3 %>%  select(1:7,11,9)
colnames(df3)[7] <- "语文"

df3 <- df3[!grepl(pattern = "特殊",x = df3$备注),]
df3 <- df3[!grepl(pattern = "休",x = df3$备注),]
df3 <- df3[!grepl(pattern = "借读",x = df3$备注),]

df3$语文[grepl(pattern = "缺",x = df3$语文)] <- NA
df3$数学[grepl(pattern = "缺",x = df3$数学)] <- NA

df_raw <- df3[,3:8]
df_raw$语文 <- as.numeric(df_raw$语文)
df_raw$数学 <- as.numeric(df_raw$数学)
# 特殊不计不纳入分析

# 如果原表头是中文，可以这样统一改成英文变量名，后续写代码更顺：
df <- df_raw %>%
  rename(
    class      = 班级,
    name       = 姓名,
    gender     = 性别,
    student_id = 学号,
    chinese    = 语文,
    math       = 数学
  ) %>%
  mutate(
    # 性别、班级转成因子，方便分组
    gender = factor(gender),
    class  = factor(class),
    # 总分
    total  = (chinese + math)/2,
    # 优分 / 及格 标记（>=95, >=60）
    chinese_excellent = chinese >= 95,
    math_excellent    = math >= 95,
    chinese_pass      = chinese >= 60,
    math_pass         = math >= 60
  )

head(df)

df_long <- df %>%
  pivot_longer(
    cols = c(chinese, math, total),
    names_to = "subject",
    values_to = "score"
  ) %>%
  mutate(
    subject = factor(subject,
                     levels = c("chinese", "math", "total"),
                     labels = c("语文", "数学", "总分"))
  )
class_order <- df %>%
  group_by(class) %>%
  summarise(mean_total = mean(total, na.rm = TRUE)) %>%
  arrange(desc(mean_total)) %>%   # 从高到低排序
  pull(class)
# 把这个顺序映射到 df_long 里
df_long <- df_long %>%
  mutate(class = factor(class, levels = class_order))


order <- unique(df_long$class)
head(order)
# 假设 df 里已经有 chinese、math、total 三列
class_mean <- df %>%
  group_by(class) %>%
  summarise(
    mean_chinese = mean(chinese, na.rm = TRUE),
    mean_math    = mean(math,    na.rm = TRUE),
    mean_total   = mean(total,   na.rm = TRUE)
  )

class_mean$class <- factor(class_mean$class,levels = order)


grade_mean <- df %>%
  summarise(
    mean_chinese_all = mean(chinese, na.rm = TRUE),
    mean_math_all    = mean(math,    na.rm = TRUE),
    mean_total_all   = mean(total,   na.rm = TRUE)
  )

y_chi   <- grade_mean$mean_chinese_all
y_math  <- grade_mean$mean_math_all
y_total <- grade_mean$mean_total_all

# 用于标注位置：大致放在中间那个班上方
x_mid <- (nrow(class_mean) + 1) / 2


# 各班语文、数学、总成绩排名-------------------------------------------------------

p_chinese <- ggplot(class_mean,
                    aes(x = class,
                        y = mean_chinese)) +
  geom_col(fill = "#FFBE7A") +
  # 年级语文均分线
  geom_hline(yintercept = y_chi,
             linetype = "dashed",
             colour  = "red") +
  # 标注年级均值
  annotate("text",
           x = x_mid,
           y = y_chi,
           label = paste0("年级均值 = ", round(y_chi, 1)),
           vjust = 4,
           size  = 4) +
  # 只对“低于年级均值”的班级加数值标注
  geom_text(
    data = subset(class_mean, mean_chinese < y_chi),
    aes(label = round(mean_chinese, 1)),
    vjust = -0.3,
    colour = "black",
    size = 3
  ) +
  labs(
    x = "班级",
    y = "语文平均分",
    title = "各班语文平均分（低于年级均值班级标注）"
  ) +
  theme_jgfbw()
p_chinese

p_math <- ggplot(class_mean,
                 aes(x = class,
                     y = mean_math)) +
  geom_col(fill = "#82B0D2") +
  geom_hline(yintercept = y_math,
             linetype = "dashed",
             colour  = "red") +
  annotate("text",
           x = x_mid,
           y = y_math,
           label = paste0("年级均值 = ", round(y_math, 1)),
           vjust = 4,
           size  = 4) +
  geom_text(
    data = subset(class_mean, mean_math < y_math),
    aes(label = round(mean_math, 1)),
    vjust = -0.3,
    colour = "black",
    size = 3
  ) +
  labs(
    x = "班级",
    y = "数学平均分",
    title = "各班数学平均分（低于年级均值班级标注）"
  ) +
  theme_jgfbw()
p_math

p_total <- ggplot(class_mean,
                  aes(x = class,
                      y = mean_total)) +
  geom_col(fill = "#BEB8DC") +
  geom_hline(yintercept = y_total,
             linetype = "dashed",
             colour  = "red") +
  annotate("text",
           x = x_mid,
           y = y_total,
           label = paste0("年级均值 = ", round(y_total, 1)),
           vjust = 4,
           size  = 4) +
  geom_text(
    data = subset(class_mean, mean_total < y_total),
    aes(label = round(mean_total, 1)),
    vjust = -0.3,
    colour = "black",
    size = 3
  ) +
  labs(
    x = "班级",
    y = "总分平均分",
    title = "各班总分平均分（低于年级均值班级标注）"
  ) +
  theme_jgfbw()

p_chinese / p_math / p_total &   theme(
  axis.text.x = element_text(
    angle = 90,
    hjust = 1,
    vjust = 0.5
  )
)
ggsave("03.figure/M_AllScore.pdf",width = 12,height = 10)



# 箱线图 + 散点，看各班整体分布
ggplot(df_long, aes(x = class, y = score)) +
  # 箱线稍微收窄
  geom_boxplot(width = 0.4, outlier.shape = NA) +
  # 散点建议用 jitter，而不是 geom_point(width = ...)
  geom_jitter(width = 0.1, alpha = 0.6) +
  # 添加 80 分和 60 分的水平虚线
  geom_hline(yintercept = 95, linetype = "dashed", colour = "green") +
  geom_hline(yintercept = 80, linetype = "dashed", colour = "blue") +
  geom_hline(yintercept = 60, linetype = "dashed", colour = "red") +
  facet_wrap(~ subject, nrow = 3, scales = "free_x") +
  labs(x = "班级", y = "分数", title = "不同班级各科成绩分布") +
  theme_jgfbw()

# 各班总成绩稳定性-------------------------------------------------------

class_desc <- df %>%
  group_by(class) %>%
  summarise(
    n_chi     = sum(!is.na(chinese)),
    n_math    = sum(!is.na(math)),
    n_total   = sum(!is.na(total)),
    mean_chi  = mean(chinese, na.rm = TRUE),
    sd_chi    = sd(chinese, na.rm = TRUE),
    mean_math = mean(math, na.rm = TRUE),
    sd_math   = sd(math, na.rm = TRUE),
    mean_total = mean(total, na.rm = TRUE),
    sd_total   = sd(total, na.rm = TRUE)
  )
class_desc

ggplot(data = class_desc,aes(x = mean_total,y = sd_total))+
  geom_point()+
  theme_jgfbw()+
  stat_cor(method = "lm")



# 各班优分率（≥95 分）比较与排名 -------------------------------------------------------

excellent_rate <- df_long %>%
  filter(subject %in% c("语文", "数学")) %>%
  group_by(class, subject) %>%
  summarise(
    n            = sum(!is.na(score)),
    n_excellent  = sum(score >= 95, na.rm = TRUE),
    rate_excellent = if_else(n > 0, n_excellent / n, NA_real_),
    .groups = "drop"
  )

excellent_rate

excellent_rank <- excellent_rate %>%
  group_by(subject) %>%
  arrange(subject, desc(rate_excellent))

excellent_rank

# 可视化：各班优分率条形图（不再按百分比重排，使用原始 class 顺序）
excellent_rate$class <- factor(excellent_rate$class ,levels = order)
P1 <- ggplot(excellent_rate,
       aes(x = class,
           y = rate_excellent,
           fill = subject)) +
  geom_col(position = position_dodge(width = 0.7)) +
  coord_flip() +
  scale_y_continuous(labels = scales::percent_format(accuracy = 1)) +
  scale_fill_manual(values = c("语文" = "#FFBE7A",
                               "数学" = "#82B0D2")) +
  labs(x = "班级", y = "优分率（≥95分）",
       title = "不同班级语文/数学优分率比较") +
  theme_jgf()
P1

  
# 各班待优生（<=80 分）比较与排名 -------------------------------------------------------
normal_rate <- df_long %>%
  filter(subject %in% c("语文", "数学")) %>%
  group_by(class, subject) %>%
  summarise(
    n        = sum(!is.na(score)),
    n_normal   = sum(score <= 80, na.rm = TRUE),
    rate_normal = if_else(n > 0, n_normal / n, NA_real_),
    .groups = "drop"
  )

normal_rate

# 可视化：各班及格率条形图（配色与优分率一致，班级顺序也不重排）
normal_rate$class <- factor(normal_rate$class ,levels = order)
P2 <- ggplot(normal_rate,
       aes(x = class,
           y = rate_normal,
           fill = subject)) +
  geom_col(position = position_dodge(width = 0.7)) +
  coord_flip() +
  scale_y_continuous(labels = scales::percent_format(accuracy = 1)) +
  scale_fill_manual(values = c("语文" = "#FFBE7A",
                               "数学" = "#82B0D2")) +
  labs(x = "班级", y = "待优生<=80分）",
       title = "不同班级语文/数学及格率比较") +
  theme_jgf()


P2

P1+P2
ggsave("03.figure/M_优分率与普分率.pdf",width = 8,height = 8)




library(dplyr)
library(ggplot2)

# 计算综合平均分（仅保留至少有一科成绩的学生，如果你希望“两科都不缺”才算，可以改成 filter(!is.na(chinese) & !is.na(math))）
df_level <- df %>%
  mutate(
    avg_score = (chinese + math) / 2
  ) %>%
  filter(!is.na(avg_score)) %>%
  mutate(
    level = case_when(
      avg_score >= 95 ~ "优秀生（≥95）",
      avg_score >= 80 ~ "普通生（80–95）",
      avg_score >= 60 ~ "待优生（60–80）",
      TRUE            ~ "危险生（<60）"
    )
  )
pie_df <- df_level %>%
  count(class, level, name = "n") %>%  # 每个班、每个层级人数
  group_by(class) %>%
  mutate(
    prop = n / sum(n)                  # 在同一班级内做比例
  ) %>%
  ungroup()

pie_df

suggest_df
library(readr)

write_excel_csv(
  suggest_df,
  "04.table/suggest_df.csv"
)
# 定义一个固定的配色（按层级）
level_colors <- c(
  "优秀生（≥95）"   = "#4DAF4A",  # 绿色，代表优秀
  "普通生（80–95）" = "#377EB8",
  "待优生（60–80）" = "#FFBE7A",
  "危险生（<60）"   = "#E41A1C"   # 红色，代表风险
)


pie_df$class <- factor(pie_df$class,levels = order)
p_pie <- ggplot(pie_df,
                aes(x = "",
                    y = prop,
                    fill = level)) +
  geom_col(width = 1, colour = "white") +
  coord_polar(theta = "y") +
  facet_wrap(~ class) +
  geom_text(
    aes(label = scales::percent(prop, accuracy = 1)),
    position = position_stack(vjust = 0.5),
    size = 3
  ) +
  scale_fill_manual(values = level_colors) +
  labs(
    x = NULL,
    y = NULL,
    fill  = "学生层级",
    title = "各班语文+数学综合平均分层级构成（饼图）"
  ) +
  theme_jgfbw() +
  theme(
    axis.title = element_blank(),
    axis.text  = element_blank(),
    axis.ticks = element_blank(),
    panel.grid = element_blank()
  )

p_pie
ggsave(
  filename = "03.figure/学生分布图.pdf",
  plot     = p_pie,
  width    = 10,
  height   = 8,
  dpi      = 300
)



# 语文与数学成绩的相关性分析 -------------------------------------------------------
model <- lm(math ~ chinese, data = df)
model

df_bias <- df %>%
  mutate(
    math_pred = predict(model),
    residual  = math - math_pred    # 数学实际值 - 模型预测值
  ) %>%
  arrange(residual)                 # 从最“偏弱数学”排到最“偏强数学”




ggplot(df, aes(x = chinese, y = math)) +
  geom_point(size = 2) +
  geom_smooth(method = "lm", se = FALSE) +
  labs(
    x = "语文成绩",
    y = "数学成绩",
    title = "语文与数学成绩相关性（按班级区分）"
  ) +
  stat_cor()+
  theme_jgf()


# 性别描述统计
gender_desc <- df %>%
  group_by(gender) %>%
  summarise(
    n           = n(),
    mean_chi    = mean(chinese),
    sd_chi      = sd(chinese),
    mean_math   = mean(math),
    sd_math     = sd(math),
    mean_total  = mean(total),
    sd_total    = sd(total)
  )

gender_desc

# t 检验：女 vs 男
t_chi   <- t.test(chinese ~ gender, data = df)  # 语文
t_math  <- t.test(math    ~ gender, data = df)  # 数学
t_total <- t.test(total   ~ gender, data = df)  # 总分

 t_chi
t_math
t_total

# 统计表输出与“提优补差”建议 -------------------------------------------------------

class_summary <- df %>%
  group_by(class) %>%
  summarise(
    n              = n(),
    mean_chi       = mean(chinese),
    mean_math      = mean(math),
    mean_total     = mean(total),
    chi_excellent_rate  = mean(chinese_excellent),
    math_excellent_rate = mean(math_excellent),
    chi_pass_rate       = mean(chinese_pass),
    math_pass_rate      = mean(math_pass)
  )

class_summary
# 如需导出：
# write.csv(class_summary, "class_summary_grade2.csv", row.names = FALSE)


gender_summary <- df %>%
  group_by(gender) %>%
  summarise(
    n              = n(),
    mean_chi       = mean(chinese),
    mean_math      = mean(math),
    mean_total     = mean(total),
    chi_excellent_rate  = mean(chinese_excellent),
    math_excellent_rate = mean(math_excellent)
  )

gender_summary


# 边缘学生”筛查（用于精准补差）：例如离优分线不远的学生（90–94 分段
math_focus <- df %>%
  filter(math >= 85, math < 95) %>%  # 区间可根据你学校标准调整
  arrange(class, math)

math_focus

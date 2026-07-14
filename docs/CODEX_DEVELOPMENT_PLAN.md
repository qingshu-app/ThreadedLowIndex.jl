# ThreadedLowIndex.jl：Codex 分阶段开发总计划

> 计划文档版本：3.0<br>
> 项目性质：基于数学规格的独立重实现，不是 GAP/lowx 的源码移植<br>
> 目标语言：Julia<br>
> 核心输入：纯 Julia `PresentationData`<br>
> OSCAR 输入：通过 package extension 接受 `Oscar.FPGroup`<br>
> 最终目标：正确、可验证、可转换回 OSCAR、支持多线程的低指标子群共轭类搜索器
>
> 计划完成后的发布决定（2026-07-12）：项目采用 MIT License，正式文本见
> 仓库根目录 `LICENSE`。此决定由用户明确作出，不改变下文“不得由 Codex
> 擅自选择许可证”的开发阶段约束。

---

# 一、给 Codex 的总执行指令

你正在开发 Julia 包 `ThreadedLowIndex.jl`，模块名为 `ThreadedLowIndex`。

必须严格遵守以下规则。

## 1.1 每次只执行一个阶段

1. 用户会明确指定当前阶段，例如“执行阶段 3”。
2. 只实现该阶段列出的内容。
3. 不得因为后续代码看起来简单而提前实现下一阶段。
4. 可以添加当前阶段所必需的最小内部接口，但不得顺手实现后续功能。
5. 当前阶段测试未通过时，不得声称该阶段完成。
6. 当前阶段门禁未通过时，不得进入下一阶段。

## 1.2 开始编码前

每次执行阶段前必须：

1. 检查当前仓库结构；
2. 阅读 `Project.toml`、`src/ThreadedLowIndex.jl`、现有测试和相关文档；
3. 确认前置阶段是否已经完成；
4. 识别现有公开 API，避免无理由破坏；
5. 给出本阶段简短实施计划；
6. 只修改与本阶段直接相关的文件。

如果仓库现状与计划冲突，优先保持 correctness，并在阶段报告中明确说明冲突和处理方式。

## 1.3 完成编码后

必须：

1. 运行本阶段相关测试；
2. 在条件允许时运行全部 core tests；
3. 不得伪造测试成功；
4. 如果 Julia、OSCAR 或 GAP 在环境中不可用，记录准确命令和准确错误；
5. 检查是否意外引入 OSCAR/GAP 到纯 Julia 核心；
6. 总结修改文件、实现内容、测试结果和遗留问题；
7. 停止，不自动进入下一阶段。

## 1.4 每个阶段的最终报告格式

每次完成一个阶段后，使用以下格式：

```text
阶段：<编号和名称>
状态：完成 / 部分完成 / 未完成

实现内容：
- ...

修改文件：
- path/to/file

测试命令：
- ...

测试结果：
- 通过：...
- 失败：...
- 未运行：...（说明原因）

阶段门禁：
- [x] ...
- [ ] ...

已知问题或假设：
- ...

下一阶段前置条件：
- ...
```

## 1.5 代码质量要求

1. 优先正确性、清晰性和可测试性；
2. 第一版不做无证据的微优化；
3. 第一版不滥用 `@inbounds`、`@simd`、生成函数或复杂宏；
4. 不使用全局可变搜索状态；
5. 公开 API 必须有 docstring；
6. 关键内部函数应有简短注释说明不变量，而不是逐行复述代码；
7. 所有用户输入在边界层验证；
8. 错误使用 `ArgumentError`、`DimensionMismatch` 或更合适的明确异常；
9. 新增依赖必须有必要性说明；
10. 测试不得依赖输出顺序，除非本项目明确承诺确定顺序；
11. 不删除失败测试来“修复”构建；
12. 不通过降低验证强度掩盖算法错误。

---

# 二、独立重实现边界

## 2.1 允许

1. 使用有限展示群、陪集作用、Schreier 方法、置换作用等公开数学理论；
2. 使用 OSCAR 的公开 API 提取 presentation 和转换最终结果；
3. 在测试目录中调用 GAP 的公开低指标子群接口作为 correctness oracle；
4. 比较 Julia 与 GAP 的最终数学结果；
5. 参考公开用户文档确认输入输出语义；
6. 编写与 GAP 内部实现结构无关的纯 Julia 搜索算法。

## 2.2 禁止

1. 不得阅读、复制或逐行翻译 GAP `lowx` 或低指标子群搜索器源码；
2. 不得照搬 GAP 私有数据结构、控制流或剪枝实现；
3. 不得在 `src/` 中调用 GAP；
4. 不得在 `src/` 中依赖 OSCAR；
5. 不得在 `ext/` 中调用 GAP 的低指标子群算法；
6. 不得在搜索热路径保存 GAP object 或 OSCAR object；
7. 不得使用 GAP 完成 relator propagation、branching、canonicalization 或搜索；
8. 不得把 GAP 生成的 partial table 作为 Julia 搜索输入；
9. 不得使用 GAP 搜索结果指导 Julia 分支选择；
10. 不得以“与 GAP 内部行为一致”为理由改变本项目已证明的数学不变量。

## 2.3 目录边界

```text
src/                 纯 Julia 核心；禁止 Oscar 和 GAP
ext/                 OSCAR 公开 API 适配；禁止 GAP 低指标搜索

test/unit/           纯 Julia 单元测试
test/exhaustive/     纯 Julia 小规模独立 oracle
test/oscar/          OSCAR 互操作测试
test/gap_oracle/     唯一允许调用 GAP 低指标函数的目录
```

建立：

```text
docs/INDEPENDENT_IMPLEMENTATION.md
```

说明上述边界。

---

# 三、项目目标和非目标

## 3.1 项目目标

输入一个有限展示：

\[
G=\langle x_1,\ldots,x_r\mid R_1,\ldots,R_s\rangle,
\]

搜索：

1. 所有指数不超过 `max_index` 的子群共轭类；
2. 或所有指数恰好为 `exact_index` 的子群共轭类；
3. 支持 `required`：目标子群必须包含指定元素；
4. 支持 `excluded`：目标子群不能包含指定元素的任何共轭；
5. 输出完整、传递的右陪集作用；
6. 结果可转换为 OSCAR `SubFPGroup`；
7. 结果可输出生成元置换；
8. 搜索核心为纯 Julia；
9. 在正确性稳定后支持 task-based 多线程；
10. 使用 GAP 仅作测试 oracle。

## 3.2 非目标

第一版不要求：

1. 与 GAP 输出相同顺序；
2. 与 GAP 使用相同搜索树；
3. 与 GAP 使用相同标准化形式；
4. 复刻 GAP 性能；
5. 在第一阶段实现 coincidence union-find；
6. 在第一阶段实现 partial conjugacy pruning；
7. 在第一阶段实现 streaming、checkpoint 或恢复；
8. 自动简化 presentation；
9. 自动执行 Tietze 变换；
10. 对任意大指标都具有可接受运行时间。

---

# 四、固定数学约定

这些约定写入 `docs/INVARIANTS.md`，一旦阶段 0 完成，不得随意改变。

## 4.1 右陪集和右作用

目标子群为 `K ≤ G`。

使用右陪集：

\[
K t_i.
\]

定义：

```text
table[i, col(x)] = j
```

表示：

\[
(Kt_i)x=Kt_j,
\]

或：

\[
i^x=j.
\]

## 4.2 Word 表示和作用顺序

内部 word：

```julia
[1, 2, -1]
```

表示：

\[
x_1x_2x_1^{-1}.
\]

沿 word 从左到右作用：

```text
row --x₁--> row₁ --x₂--> row₂ --x₁⁻¹--> row₃
```

不得反转 word。

## 4.3 列顺序

固定为：

```text
x₁, x₁⁻¹, x₂, x₂⁻¹, ..., xᵣ, xᵣ⁻¹
```

```julia
col(+i) = 2i - 1
col(-i) = 2i

invcol(2i - 1) = 2i
invcol(2i)     = 2i - 1
```

提供反函数：

```julia
letter_from_col(c)
```

## 4.4 Base row

row `1` 表示 `K` 本身。

因此：

```text
1^w = 1
```

当且仅当 `w ∈ K`。

## 4.5 完整合法 table

完整 table 必须满足：

1. 所有 active rows 的所有 entries 非零；
2. 所有 entries 属于 `1:nrows`；
3. 正逆列一致；
4. 每个正生成元列是 `1:nrows` 上的置换；
5. 每个 relator 在每个 row 上闭合；
6. 从 row 1 出发作用传递；
7. index 条件正确；
8. required words 固定 row 1；
9. excluded words 没有任何固定点。

## 4.6 `required`

`required_words = [h₁, ..., hₘ]` 表示：

\[
\langle h_1,\ldots,h_m\rangle\le K.
\]

等价于：

```text
1^hᵢ = 1
```

## 4.7 `excluded`

`excluded_words = [w₁, ..., wₖ]` 表示 `K` 不包含任何 `wᵢ` 的共轭。

在右陪集作用中等价于：

```text
对每个 row i，i^w ≠ i
```

## 4.8 Rooted standard numbering

搜索 raw table 使用固定标准编号：

1. 初始只有 row 1；
2. 总是在 row-major 顺序中选择第一个未知 entry；
3. 分支 target 依次枚举所有已有 rows；
4. 唯一允许的新 target 是 `nrows + 1`；
5. 不允许跳号创建 row；
6. propagation 不创建新 row；
7. 每个新 row 都由已有 row 的某个生成元 image 创建；
8. 因此每个 active row 从 row 1 可达。

## 4.9 第一版不做 coincidence merging

如果某分支创建新 row，后续关系要求它等于一个不同的已有 row，则当前分支判为 contradiction，不在当前分支执行 row merge。

完备性依据：正确的较小 table 已在最初分支点选择该已有 target 的另一分支中出现。

此结论只在以下条件下成立：

1. 总是选择第一个未知 entry；
2. 枚举全部已有 targets；
3. 最多创建 `nrows + 1`；
4. propagation 不创建 rows；
5. 不改变标准 augmentation 规则。

任何改变 branch cell 选择规则的优化都必须重新给出完备性论证。

---

# 五、总体架构

```text
Oscar.FPGroup
      │
      │  ext/ThreadedLowIndexOscarExt.jl
      ▼
PresentationData
      │
      │  pure Julia search kernel
      ▼
LowIndexSearchResult
      │
      ├── complete coset-table class representatives
      ├── canonical conjugacy keys
      ├── statistics
      └── completion status
            │
            ├── Schreier generators
            ├── generator permutation vectors
            └── OSCAR SubFPGroup conversion
```

GAP oracle 独立：

```text
test/gap_oracle/
```

---

# 六、建议仓库结构

```text
ThreadedLowIndex/
    Project.toml
    README.md

    src/
        ThreadedLowIndex.jl
        Words.jl
        PresentationData.jl
        CosetTables.jl
        Equations.jl
        Propagation.jl
        Validation.jl
        Search.jl
        Canonical.jl
        Results.jl
        Schreier.jl
        Stats.jl
        ParallelSearch.jl

    ext/
        ThreadedLowIndexOscarExt.jl

    test/
        Project.toml
        runtests.jl

        unit/
            test_words.jl
            test_presentation_data.jl
            test_coset_tables.jl
            test_equations.jl
            test_propagation.jl
            test_validation.jl
            test_search_serial.jl
            test_canonical.jl
            test_schreier.jl
            test_stats.jl

        exhaustive/
            PermutationOracle.jl
            ExplicitActionIsomorphism.jl
            test_exhaustive_oracle.jl
            test_random_small_presentations.jl

        oscar/
            test_presentation_extraction.jl
            test_constraint_conversion.jl
            test_oscar_subgroup_conversion.jl
            test_oscar_permutation_action.jl

        gap_oracle/
            GapOracle.jl
            test_gap_oracle_basic.jl
            test_gap_oracle_constraints.jl

        threading/
            test_seed_generation.jl
            test_thread_consistency.jl
            test_thread_determinism.jl

    docs/
        DEVELOPMENT_PLAN.md
        INVARIANTS.md
        ALGORITHM.md
        INDEPENDENT_IMPLEMENTATION.md
        ORACLE_TESTING.md

    benchmark/
        benchmarks.jl
        presentations.jl

    scripts/
        check_layering.jl
```

OSCAR 使用 weak dependency 和 package extension。不要在不知道实际 UUID 时猜测；从当前 Julia registry 或已安装 OSCAR 项目元数据中取得真实 UUID。

---

# 七、核心数据类型

## 7.1 Word

```julia
const Letter = Int
const Word = Vector{Letter}
```

公共构造入口接受 `AbstractVector{<:Integer}`，内部复制成 `Vector{Int}`。

实现：

```julia
inverse_letter(letter::Integer)::Int
inverse_word(word::AbstractVector{<:Integer})::Word
free_reduce(word::AbstractVector{<:Integer})::Word
multiply_words(left, right)::Word
validate_word(word, ngens)::Nothing
word_to_string(word, names; compact=true)::String
```

非法 letter：

```text
0
abs(letter) > ngens
```

## 7.2 PresentationData

```julia
struct PresentationData
    ngens::Int
    relators::Vector{Word}
    gen_names::Vector{String}
end
```

构造时：

1. `ngens ≥ 0`；
2. names 数量等于 `ngens`；
3. words 复制为 `Vector{Int}`；
4. 验证 letters；
5. 自由约化 relators；
6. 删除空 relator；
7. 可删除完全重复 relator；
8. 不做 Tietze 变换；
9. 不添加循环移位；
10. 不调用外部群算法。

## 7.3 SearchProblem

```julia
struct SearchProblem
    presentation::PresentationData
    max_index::Int
    exact_index::Union{Nothing, Int}
    required_words::Vector{Word}
    excluded_words::Vector{Word}
    impossible::Bool
end
```

构造时：

1. `max_index ≥ 1`；
2. 若给定 exact index，则 `1 ≤ exact_index ≤ max_index`；
3. 所有 constraint words 自由约化和验证；
4. required 中 identity word 删除；
5. excluded 中 identity word 令 `impossible=true`；
6. 删除重复 words；
7. 检查 `max_index ≤ typemax(Int32)`。

## 7.4 SearchState

```julia
const Coset = Int32

mutable struct SearchState
    table::Matrix{Coset}
    nrows::Int
end
```

第一版：

```julia
table = zeros(Int32, max_index, 2 * ngens)
```

仅：

```julia
table[1:nrows, :]
```

是 active table。

`SearchState` 不保存：

- presentation；
- relators；
- constraints；
- GAP/OSCAR object；
- canonical key；
- Schreier words；
- collector；
- global stats。

## 7.5 AssignmentStatus

```julia
@enum AssignmentStatus::UInt8 begin
    AssignmentUnchanged
    AssignmentApplied
    AssignmentConflict
    AssignmentIndexLimit
end
```

## 7.6 EquationScanResult

```julia
@enum EquationScanStatus::UInt8 begin
    EquationSatisfied
    EquationForced
    EquationUnresolved
    EquationContradiction
end

struct EquationScanResult
    status::EquationScanStatus
    row::Int32
    letter::Int
    target::Int32
end
```

对于非 forced 状态，row/letter/target 使用明确无效值并由构造辅助函数统一创建。

## 7.7 CanonicalKey

```julia
struct CanonicalKey
    nrows::Int
    ncols::Int
    data::Vector{Int32}
end
```

要求：

1. 构造时复制 data；
2. 包内部不得修改已插入 Dict/Set 的 key；
3. 定义内容 `==`；
4. 定义 `hash`；
5. 定义显式字典序比较；
6. 不只存 hash；
7. hash 相同仍必须比较完整 data。

## 7.8 结果类型

```julia
struct LowIndexTableClass
    table::Matrix{Int32}
    canonical_key::CanonicalKey
end
```

`table` 是裁剪后的完整矩阵：

```text
index × 2ngens
```

它是满足 required 的 rooted witness。

不重复保存可推导内容。

提供：

```julia
subgroup_index(result)::Int
number_of_generators(result)::Int
generator_permutation_vectors(result)
coset_representatives(result)
schreier_generators(result)
```

## 7.9 SearchStatus 和结果

```julia
struct SearchStatus
    complete::Bool
    reason::Symbol
end

struct LowIndexSearchResult
    classes::Vector{LowIndexTableClass}
    stats::LowIndexStats
    status::SearchStatus
end
```

预留 reason：

```text
:completed
:node_limit
:class_limit
:time_limit
:cancelled
```

第一版至少实现：

```text
:completed
:node_limit
```

---

# 八、核心算法规格

## 8.1 列函数

```julia
col(letter::Integer)::Int
invcol(column::Integer)::Int
letter_from_col(column::Integer)::Int
```

必须互为一致映射。

## 8.2 lookup

```julia
lookup(state, row, letter)::Int32
```

检查：

1. active row；
2. 有效 letter；
3. 返回 `0` 表示未知。

## 8.3 assign_existing!

```julia
assign_existing!(state, row, letter, target)::AssignmentStatus
```

只允许：

```text
1 ≤ row ≤ nrows
1 ≤ target ≤ nrows
```

同时强制：

```text
row^letter = target
target^(-letter) = row
```

行为：

- 两边都未知：写两边，`Applied`；
- 一边已知兼容：补另一边，`Applied`；
- 两边都已知兼容：`Unchanged`；
- 任一已有值冲突：`Conflict`。

不得创建 row。

## 8.4 create_and_assign!

```julia
create_and_assign!(state, row, letter, max_index)::AssignmentStatus
```

只能由搜索分支调用。

要求 branch cell 当前未知。

创建：

```text
target = nrows + 1
```

写正逆 entries，并增加 `nrows`。

不得：

- 跳号；
- 超过上限；
- 在 propagation 中调用。

## 8.5 通用 equation

所有关系统一为：

\[
start^{word}=target.
\]

relator：

```text
row^relator = row
```

required：

```text
1^word = 1
```

## 8.6 双向 scan_equation

```julia
scan_equation(state, start, word, target)::EquationScanResult
```

算法：

1. 从 start 沿 word 左端扫描已知前缀；
2. 若完整，则检查终点是否 target；
3. 否则从 target 沿逆 letters 扫描已知后缀；
4. 若前后只剩一个缺口，返回 forced assignment；
5. 若仍有至少两个未知位置，返回 unresolved；
6. 若完整但终点错误，返回 contradiction。

空 word：

```text
start == target -> satisfied
start != target -> contradiction
```

第一版 propagation 的 forced assignment 只连接已有 rows。

## 8.7 Fixpoint propagation

```julia
propagate!(state, problem, stats)::Bool
```

反复扫描直到没有新 assignment：

```text
for every active row
    for every relator
        row^relator = row

for every required word
    1^word = 1
```

遇到 contradiction 返回 false。

第一版允许全量重扫，不实现增量 queue。

不需要为了 correctness 添加 relator 循环移位或 inverse；这些可作为后期传播优化，但加入前必须回归测试。

## 8.8 Branch selection

第一版固定：

```text
active table 中 row-major 第一个 0
```

```julia
first_undefined(state)::Union{Nothing, Tuple{Int,Int}}
```

不要改成任意 heuristic。

## 8.9 Branch targets

对 branch cell：

```text
1, 2, ..., nrows
```

依次尝试已有 target。

若未达到有效最大指标，再尝试：

```text
nrows + 1
```

## 8.10 Serial DFS

```julia
search_serial!(collector, state, problem, stats, limits)
```

顺序：

1. limits 检查；
2. 统计 node；
3. propagation；
4. 若 contradiction，返回；
5. 找 branch cell；
6. 若完整，调用独立 validator；
7. 满足条件则 canonicalize 并加入 collector；
8. 否则复制 child state 枚举 targets。

第一版使用 state copying。

## 8.11 exact index

若 `exact_index=n`：

1. 新 row 上限设为 n；
2. 完整 table 只有 `nrows==n` 才接受；
3. 小于 n 的完整 action 被丢弃；
4. 不承诺搜索成本大幅下降。

---

# 九、独立完整表验证器

实现：

```julia
validate_complete_table(table, problem; require_standard=false)
```

验证器不得通过调用 propagation 来判断合法性。

必须用简单直接逻辑检查：

1. matrix 维度；
2. 非零；
3. entry range；
4. inverse consistency；
5. 正生成元列是 permutation；
6. relators 在每 row 上闭合；
7. transitivity；
8. required；
9. excluded；
10. max/exact index；
11. 可选 rooted standard numbering。

实现独立完整 word evaluator：

```julia
trace_complete_word(table, start, word)::Int
```

不得调用 partial scan。

验证器应能返回可诊断报告，至少包含：

```julia
struct ValidationReport
    valid::Bool
    reason::Symbol
    row::Int
    column::Int
    word_index::Int
end
```

也可先实现简单 `Bool` 加内部辅助，但测试失败必须有足够诊断。

---

# 十、Canonical 共轭去重

## 10.1 standardize_from_base

```julia
standardize_from_base(table, base)::Matrix{Int32}
```

固定列顺序扫描：

1. base 编号为 1；
2. 从新 row 1 开始；
3. 按所有列顺序扫描；
4. 第一次遇到旧 target 时分配下一个新编号；
5. action 必须访问全部 rows；
6. 用 old-to-new 映射构造新表。

只接受完整传递 table。

## 10.2 row-major serialization

Julia matrix 是 column-major，因此不得直接使用 `vec(table)` 作为 row-major key。

实现显式 row-major：

```julia
serialize_table_row_major(table)::Vector{Int32}
```

## 10.3 canonical_conjugacy_key

```julia
canonical_conjugacy_key(table)::CanonicalKey
```

对每个 base：

1. `standardize_from_base(table, base)`；
2. row-major serialize；
3. 取字典序最小序列。

key 比较必须使用明确的 `lexless`，不要假设数组默认支持所需全序。

## 10.4 数学语义

对相同有序生成元和相同列约定的完整传递 actions：

```text
canonical keys 相同
⇔ actions 作为未定基点 G-sets 同构
⇔ 对应稳定子属于同一 G-共轭类
```

key 不是 presentation-independent 群不变量。

## 10.5 key 与 witness 分离

canonical 最小 base 可能不满足 required。

因此：

- canonical table 只用于 key；
- 返回 `table` 必须是搜索发现的、row 1 满足 required 的 rooted witness；
- 不得把 canonical 最小 rerooted table 自动替换为返回 witness。

## 10.6 ResultCollector

```julia
mutable struct ResultCollector
    by_key::Dict{CanonicalKey, LowIndexTableClass}
end
```

相同 key 时保留：

```text
满足约束的 rooted standard tables 中，row-major serialization 最小者
```

这样 serial/threaded merge 都确定。

最终结果排序：

```text
(index, canonical_key)
```

---

# 十一、纯 Julia 独立 permutation oracle

该 oracle 只用于小 index 测试，放在：

```text
test/exhaustive/
```

不得调用：

- partial table search；
- propagation；
- branch selection；
- GAP；
- OSCAR 低指标函数。

## 11.1 枚举

对 exact degree `n`，枚举：

\[
(p_1,\ldots,p_r)\in S_n^r.
\]

其中：

```text
p_g[i] = i^x_g
```

逆生成元使用 inverse permutation。

## 11.2 检查

1. 每个 relator 作用为 identity；
2. action transitive；
3. required 固定 1；
4. excluded 无固定点；
5. 转成完整 table；
6. 计算 canonical key。

接口：

```julia
bruteforce_action_keys(problem, exact_index; max_cases=...)
```

估算：

```text
factorial(n)^ngens
```

超过 guard 时明确拒绝，避免 CI 失控。

小 permutation generator 可以在测试中独立实现，避免为 oracle 给核心包增加依赖。

## 11.3 独立 action isomorphism

为验证 canonical 模块，实现：

```julia
explicitly_isomorphic_actions(T, U)::Bool
```

对非常小 degree 枚举 row bijections `π`，检查：

```text
π(T[i,c]) == U[π(i),c]
```

测试：

```julia
@test (canonical_key(T) == canonical_key(U)) ==
      explicitly_isomorphic_actions(T, U)
```

---

# 十二、OSCAR 互操作设计

位于：

```text
ext/ThreadedLowIndexOscarExt.jl
```

OSCAR 作为 weak dependency。

## 12.1 Presentation extraction

```julia
presentation_data(G::Oscar.FPGroup)::PresentationData
```

只使用公开 API：

1. `gens(G)` 或公开生成元数量接口；
2. `relators(G)`；
3. `letters(relator)`；
4. 生成元打印名仅作为元数据。

不得读取 GAP 私有字段。

## 12.2 Constraint conversion

第一版公开 OSCAR API 接受：

```julia
required::AbstractVector{<:Oscar.FPGroupElem}
excluded::AbstractVector{<:Oscar.FPGroupElem}
```

要求元素 parent 正是输入 `G`。

不得仅凭：

- 名字相同；
- generator 数量相同；
- presentation 形式相同；

接受另一个 group 的元素。

自由群元素必须通过 `quo` 返回的 map 映射到 quotient group 后再传入。

后续可增加 subgroup convenience API，将 subgroup generators 通过 embedding 映射到 G 后转成 required words。

## 12.3 Integer word 转 OSCAR element

```julia
word_to_oscar_element(G, word)
```

使用公开 integer-word 映射接口和 `gens(G)`。

空 word 必须显式提供 identity 初值。

## 12.4 转换为 SubFPGroup

```julia
to_oscar_subgroup(G, result)
```

流程：

1. Schreier generators；
2. integer words 转 `FPGroupElem`；
3. 若映射后的有效生成元列表为空，显式处理 trivial subgroup 情况；
4. 否则调用 `sub(G, gensK; check=false)`；
5. 返回 `(K, emb)`。

少量 integration tests 验证：

```julia
index(Int, G, K) == subgroup_index(result)
```

不要在正常搜索路径为所有结果自动调用 `index`。

## 12.5 API 命名

避免覆盖 OSCAR 已有同名接口。

建议公开：

```julia
low_index_table_classes(...)
threaded_low_index_table_classes(...)
threaded_low_index_subgroup_classes(G, ...)
to_oscar_subgroup(G, class)
```

---

# 十三、Schreier generators 和 permutation output

## 13.1 Coset tree

从 row 1 按固定列顺序 BFS：

```julia
struct CosetTree
    parent::Vector{Int32}
    parent_letter::Vector{Int}
end
```

恢复：

```julia
coset_representatives(table)::Vector{Word}
```

搜索状态中不维护 representatives。

## 13.2 Schreier 公式

对 row `i` 和正生成元 `a`：

\[
s_{i,a}=t_i a t_{i^a}^{-1}.
\]

只遍历正生成元列。

步骤：

1. 构造 word；
2. 自由约化；
3. 删除空 word；
4. 去重；
5. 确定排序。

Schreier tree edge 产生空 word 是正常现象。

## 13.3 Generator permutation vectors

```julia
generator_permutation_vectors(result)
```

对正生成元 g：

```julia
p[row] = table[row, col(g)]
```

测试：

1. 每个 p 是 permutation；
2. relators 作用为 identity；
3. generated action transitive；
4. required/excluded 语义正确。

---

# 十四、Statistics 和 limits

## 14.1 Stats

建议：

```julia
struct LowIndexStats
    nodes_visited::Int
    branch_attempts::Int
    assignments::Int
    forced_assignments::Int

    complete_candidates::Int
    valid_rooted_tables::Int
    conjugacy_classes_found::Int
    duplicates_removed::Int

    assignment_conflicts::Int
    relator_contradictions::Int
    required_contradictions::Int
    excluded_rejections::Int
    index_rejections::Int

    canonicalizations::Int
    max_depth::Int
    peak_nrows::Int

    seed_count::Int
    worker_tasks::Int
    julia_threads_available::Int

    elapsed_seconds::Float64
end
```

内部可有 mutable accumulator，最终冻结为 immutable stats。

不要使用语义含糊的单一 `raw_tables_found`。

## 14.2 SearchLimits

```julia
Base.@kwdef struct SearchLimits
    max_nodes::Union{Nothing, Int} = nothing
    max_classes::Union{Nothing, Int} = nothing
end
```

第一版 limits 可以只在 serial search 完整支持 `max_nodes`。

提前终止必须：

```text
status.complete == false
```

不得把部分结果表示为完整分类。

---

# 十五、多线程设计

只在 serial、canonical、双 oracle 和 constraints 全部正确后实现。

## 15.1 使用 tasks，不使用 thread-local 数组

每个 worker task 拥有自己的：

- SearchState；
- ResultCollector；
- MutableStats；
- temporary buffers；
- 后续 trail。

禁止：

```julia
collectors[Threads.threadid()]
```

任务可能迁移线程。

## 15.2 API 参数

使用：

```julia
ntasks
```

而不是声称可以通过 keyword 动态创建 OS threads。

默认：

```julia
ntasks = Threads.nthreads(:default)
```

若当前兼容 Julia 版本不支持 threadpool 参数，则使用经验证的公开等价接口并记录兼容策略。

## 15.3 Seed generation

先串行展开若干层，生成远多于 tasks 的 seeds：

```text
seed_target = max(32, 8 * ntasks)
```

具体值可配置。

seed generation 必须保证：

1. seeds 子树互不重叠；
2. seeds 完整覆盖原搜索树未处理部分；
3. terminal solutions 不丢失；
4. contradiction states 不进入队列；
5. stats 不重复计算节点。

## 15.4 调度

可使用线程安全 `Channel{SearchState}` 或预切较多 chunks。

worker 返回：

```text
(local collector, local stats)
```

OSCAR/GAP 调用禁止进入 worker。

## 15.5 Merge

所有 tasks `fetch` 后串行 merge。

相同 key 使用 rooted witness 最小规则。

最终排序保证结果确定。

## 15.6 Thread correctness

必须比较：

1. key sets；
2. rooted witness serialization；
3. 排序后的完整结果；
4. 多次重复运行；
5. `ntasks=1,2,...`；
6. GAP oracle 仍一致。

---

# 十六、测试总策略

## 16.1 四层正确性

```text
层 1：单元测试和独立 complete-table validator
层 2：纯 Julia exhaustive permutation oracle
层 3：GAP differential oracle
层 4：OSCAR subgroup/index integration tests
```

## 16.2 不比较

与 GAP 比较时不比较：

- raw table 数量；
- raw row numbering；
- 输出顺序；
- GAP 内部标准化；
- 搜索节点；
- 运行轨迹。

只比较按 index 分桶的 canonical key sets。

## 16.3 基础群

至少覆盖：

1. trivial group / rank 0 free group；
2. `F₁ ≅ Z`；
3. `F₂` 的小 degree actions；
4. `C₂`；
5. `C₃`；
6. `C₄`；
7. `C₂ × C₂`；
8. `S₃`；
9. order 8 的二面体群，名称中明确 order；
10. 小三角群；
11. 至少一个无限 presentation 的小指标搜索。

## 16.4 可硬编码的小结果

可在基础回归中硬编码：

- trivial group 仅 index 1；
- `Z` 每个正 index 有一个子群共轭类；
- `C₂` 在 indices 1、2 各一类；
- `C₃` 在 indices 1、3 各一类；
- `C₂×C₂` 在 index 1 有 1 类、index 2 有 3 类、index 4 有 1 类；
- `S₃` 在 index 1、2、3、6 各有 1 类。

仍需使用 oracle 验证实现，不只依赖硬编码计数。

## 16.5 Metamorphic tests

以下变换结果应保持：

1. 添加重复 relator；
2. 添加 relator inverse；
3. 重排 relators；
4. required 添加重复 word；
5. excluded 添加重复 word；
6. required `[w]` 与 `[w⁻¹]`；
7. excluded `[w]` 与 `[w⁻¹]`；
8. word 与其自由约化；
9. `max_index=n` 等于 `exact_index=1:n` 结果并集；
10. `max_index=n` 的结果包含于 `max_index=n+1`；
11. excluded identity 返回空；
12. required identity 等同无 required；
13. row relabeling 不改变 canonical key；
14. rerooting 不改变 conjugacy key；
15. serial 多次执行结果确定；
16. threaded 多次执行结果确定。

## 16.6 边界条件

测试：

```text
ngens == 0
max_index == 1
max_index <= 0
exact_index > max_index
exact_index <= 0
空 relator
空 required word
空 excluded word
word 含 0
abs(letter) > ngens
重复 relator
无 relator
max_index 超过 Int32
```

---

# 十七、GAP oracle 规格

GAP 只在 `test/gap_oracle/`。

## 17.1 基础流程

```text
Oscar FPGroup
    -> GAP public LowIndexSubgroupsFpGroup
    -> 每个 subgroup 的完整 coset table
    -> Julia Matrix{Int32}
    -> canonical_conjugacy_key
    -> keys grouped by index
```

Julia：

```text
Oscar FPGroup
    -> PresentationData
    -> pure Julia search
    -> keys grouped by index
```

比较：

```julia
@test julia_keys_by_index == gap_keys_by_index
```

## 17.2 Table conversion

GAP table 通常按列给出 generator/inverse image lists；Julia 内部需要：

```text
rows = cosets
columns = x₁,x₁⁻¹,...
```

转换后必须先通过独立 validator 的结构部分。

不得假设 GAP raw table 使用与本项目相同 rooted standardization。

## 17.3 Required/excluded oracle

- required words 构造 GAP public subgroup H；
- excluded 转成 GAP public API 所需的 underlying free words；
- 这些转换代码只在测试层；
- exact index 在结果 table degree 上过滤；
- 不使用 GAP partial search state。

## 17.4 Mismatch diagnostics

失败时打印：

1. presentation；
2. random seed；
3. max/exact index；
4. required/excluded；
5. missing keys；
6. extra keys；
7. 每个 key 的 index；
8. compact table；
9. Julia validation report。

---

# 十八、分阶段开发计划

以下阶段必须按顺序执行。

---

## 阶段 0：项目骨架、边界文档和测试入口

### 目标

建立可加载的纯 Julia package，并固定独立重实现边界和数学约定。

### 实现任务

1. 创建或整理 package skeleton；
2. 建立 `src/ThreadedLowIndex.jl`；
3. 建立所有计划中的目录；
4. 建立 `test/runtests.jl`；
5. 建立 `docs/INVARIANTS.md`；
6. 建立 `docs/ALGORITHM.md`；
7. 建立 `docs/INDEPENDENT_IMPLEMENTATION.md`；
8. 建立 `docs/ORACLE_TESTING.md`；
9. 建立空的 OSCAR extension 文件；
10. 配置 weak dependency/extension，但必须使用真实 OSCAR UUID；
11. 写 `scripts/check_layering.jl` 的初版，检查 `src/` 不导入 Oscar/GAP；
12. README 说明项目仍在开发，不声称已完成低指标算法。

### 本阶段禁止

- 不实现搜索；
- 不实现 GAP oracle；
- 不实现多线程；
- 不添加性能依赖。

### 测试

```julia
using ThreadedLowIndex
```

以及：

```bash
julia --project -e 'using Pkg; Pkg.test()'
```

### 验收门禁

- package 可加载；
- core tests 可运行；
- `src/` 不依赖 Oscar/GAP；
- 四份核心文档存在；
- extension 未加载时 core 正常工作。

---

## 阶段 1：Words.jl 和 PresentationData.jl

### 目标

实现纯整数 word 基础和 presentation 容器。

### 文件

```text
src/Words.jl
src/PresentationData.jl
test/unit/test_words.jl
test/unit/test_presentation_data.jl
```

### 实现任务

1. `Letter`、`Word`；
2. `inverse_letter`；
3. `inverse_word`；
4. `free_reduce`；
5. `multiply_words`；
6. `validate_word`；
7. `word_to_string`；
8. `PresentationData` outer constructor；
9. relator normalization；
10. 防止调用方后续修改输入 vector 影响内部数据。

### 必测例子

```julia
@test free_reduce([1, -1, 2]) == [2]
@test inverse_word([1, 2, -1]) == [1, -2, -1]
@test multiply_words([1, 2], [-2, 3]) == [1, 3]
@test_throws ArgumentError validate_word([0], 2)
@test_throws ArgumentError validate_word([3], 2)
```

测试空 word、全消去、嵌套消去、输入不被修改。

### 验收门禁

- 所有 word tests 通过；
- PresentationData 不保存调用方可变输入的别名；
- 无 OSCAR/GAP 依赖。

---

## 阶段 2：CosetTables.jl 基础操作

### 目标

实现列映射、state、已有 row 赋值和新 row 创建。

### 文件

```text
src/CosetTables.jl
test/unit/test_coset_tables.jl
```

### 实现任务

1. `Coset = Int32`；
2. `SearchState`；
3. state constructor；
4. `col`；
5. `invcol`；
6. `letter_from_col`；
7. `lookup`；
8. `assign_existing!`；
9. `create_and_assign!`；
10. `copy_state`；
11. `first_undefined`；
12. active table view/copy helper；
13. assignment status enum。

### 必测不变量

1. 正向赋值自动写逆向；
2. 逆向赋值自动写正向；
3. 已有兼容赋值 unchanged；
4. 正向冲突 detected；
5. 逆向冲突 detected；
6. 新 row 恰为 `nrows+1`；
7. 超过 max index rejected；
8. inactive row lookup rejected；
9. first undefined 只扫描 active rows；
10. rank 0 table 正常。

### 验收门禁

- table primitive tests 全通过；
- propagation 尚不能创建 row；
- 所有 entries 使用 Int32，循环索引使用 Int。

---

## 阶段 3：SearchProblem、Equations 和朴素 propagation

### 目标

实现约束规范化、双向 equation scan 和 fixpoint propagation。

### 文件

```text
src/Equations.jl
src/Propagation.jl
src/PresentationData.jl 或独立 SearchProblem 文件
test/unit/test_equations.jl
test/unit/test_propagation.jl
```

### 实现任务

1. `SearchProblem`；
2. exact/max validation；
3. required/excluded normalization；
4. impossible flag；
5. equation result types；
6. `scan_equation`；
7. `propagate!`；
8. 最小 mutable stats stub，仅支持本阶段所需计数；
9. propagation 不创建 rows。

### 人工 equation tests

1. empty word satisfied；
2. empty word contradiction；
3. full path satisfied；
4. full path wrong endpoint；
5. exactly one unknown at beginning；
6. exactly one unknown in middle；
7. exactly one unknown at end；
8. two unknowns unresolved；
9. forced assignment causes inverse write；
10. forced assignment conflict；
11. required equation；
12. repeated propagation reaches fixpoint。

### 验收门禁

- scan statuses 全覆盖；
- propagation 只连接已有 rows；
- identity constraint normalization 正确；
- 无搜索代码。

---

## 阶段 4：独立完整表验证器

### 目标

在搜索前建立与 propagation 独立的完整结果验证器。

### 文件

```text
src/Validation.jl
test/unit/test_validation.jl
```

### 实现任务

1. `trace_complete_word`；
2. inverse consistency check；
3. permutation-column check；
4. transitivity BFS；
5. relator direct check；
6. required direct check；
7. excluded fixed-point check；
8. index check；
9. `ValidationReport`；
10. 可选 standard-numbering hook，实际标准化阶段后补全。

### 测试

对每种非法情况构造一个最小 table：

- zero entry；
- out-of-range；
- inverse mismatch；
- non-permutation；
- relator failure；
- disconnected action；
- required failure；
- excluded fixed point；
- wrong exact index。

### 验收门禁

- verifier 不调用 `propagate!` 或 `scan_equation`；
- 每类错误有稳定 reason；
- 手工合法 tables 通过。

---

## 阶段 5：单线程 rooted-standard raw search

### 目标

实现第一版 copy-state serial DFS。

### 文件

```text
src/Search.jl
test/unit/test_search_serial.jl
```

### 实现任务

1. internal raw collector；
2. `search_serial!`；
3. branch existing targets；
4. branch new target；
5. complete candidate validation；
6. exact/max filtering；
7. nodes/contradictions 基础 stats；
8. deterministic DFS order；
9. rooted standard invariant helper；
10. 记录不做 coincidence merge 的证明到 `docs/ALGORITHM.md`。

### 测试

先允许 raw 共轭重复。

验证每个输出：

1. complete validator 通过；
2. row 1 可达全部 rows；
3. rooted standard；
4. index 合法；
5. required/excluded 合法。

基础群：

- trivial；
- `Z` 到小 index；
- `C₂`；
- `C₃`；
- `C₂×C₂`；
- `S₃`。

### 验收门禁

- serial raw search 结束；
- 每个 raw result 独立验证通过；
- 暂不要求共轭去重；
- 无多线程。

---

## 阶段 6：Canonical key 和共轭类 collector

### 目标

在任何 GAP 对照和多线程前完成完整结果级共轭去重。

### 文件

```text
src/Canonical.jl
src/Results.jl
test/unit/test_canonical.jl
```

### 实现任务

1. `standardize_from_base`；
2. row-major serialization；
3. `lexless`；
4. `CanonicalKey` equality/hash/order；
5. `canonical_conjugacy_key`；
6. `LowIndexTableClass`；
7. `ResultCollector`；
8. rooted witness tie-break；
9. deterministic result sort；
10. validator 的 rooted standard check。

### 测试

1. 任意 row relabeling key 不变；
2. 任意 base reroot key 不变；
3. nontransitive input rejected；
4. incomplete input rejected；
5. row-major 与 column-major 区分测试；
6. key 作为 Dict key 正常；
7. duplicate raw tables 合并；
8. 不同 rooted witnesses 保留最小者；
9. required witness 不被不满足 required 的 canonical reroot 替换；
10. 搜索结果按 index/key 确定排序。

### 验收门禁

- 完整表共轭去重完成；
- serial 输出为共轭类，不再只是 raw tables；
- 尚未调用 GAP。

---

## 阶段 7：纯 Julia exhaustive permutation oracle

### 目标

建立与 partial coset-table 搜索独立的小规模 correctness oracle。

### 文件

```text
test/exhaustive/PermutationOracle.jl
test/exhaustive/ExplicitActionIsomorphism.jl
test/exhaustive/test_exhaustive_oracle.jl
```

### 实现任务

1. 小 permutation 枚举器；
2. permutation inverse；
3. 独立 word evaluator；
4. tuple recursion；
5. relator/constraint/transitivity checks；
6. table construction；
7. keys by exact index；
8. max-cases guard；
9. explicit action isomorphism。

### 测试门禁

对多个小 presentation、每个小 exact index：

```julia
@test search_keys == bruteforce_keys
```

canonical 模块：

```julia
@test (key(T) == key(U)) == explicitly_isomorphic_actions(T, U)
```

### 第一 correctness milestone

只有以下条件成立才完成：

```text
serial search keys == pure Julia exhaustive keys
```

并且是按 exact index 比较。

---

## 阶段 8：OSCAR package extension 和 presentation extraction

### 目标

使用 OSCAR 公开 API 将 `FPGroup` 转成纯 Julia presentation。

### 文件

```text
ext/ThreadedLowIndexOscarExt.jl
test/oscar/test_presentation_extraction.jl
test/oscar/test_constraint_conversion.jl
```

### 实现任务

1. 正确配置 weakdeps/extensions；
2. `presentation_data(G::Oscar.FPGroup)`；
3. `word_from_oscar_element(G, elem)`；
4. parent 验证；
5. quotient map 使用示例；
6. gen names 元数据；
7. core-only tests 不加载 Oscar。

### 测试

1. free group；
2. quotient relators；
3. identity word；
4. inverse letters；
5. 自由群元素不能直接作为 quotient constraint；
6. quotient map 映射后可以；
7. 相同 rank 的不同 group 元素 rejected；
8. `src/` 仍不 import Oscar。

### 验收门禁

- OSCAR 输入可转成纯 Julia数据；
- 搜索调用后 worker/core 不持有 OSCAR object；
- 无 GAP oracle。

---

## 阶段 9：GAP 基础差分 oracle

### 目标

比较无 required/excluded 情况下的 canonical key sets。

### 文件

```text
test/gap_oracle/GapOracle.jl
test/gap_oracle/test_gap_oracle_basic.jl
docs/ORACLE_TESTING.md
```

### 实现任务

1. 只在测试中调用 GAP public low-index API；
2. 获取每个代表 subgroup 的完整 coset table；
3. 转换列式 GAP table 为 Julia row matrix；
4. canonicalize；
5. 按 index 分桶；
6. exact index 过滤；
7. mismatch diagnostics；
8. 检查 GAP representatives 未被本项目 key 意外错误合并。

### 测试群

- `C₂`；
- `C₃`；
- `C₂×C₂`；
- `S₃`；
- 小二面体群；
- 自由群小 index；
- 小三角群。

### 第二 correctness milestone

```text
pure Julia search keys
    == pure Julia exhaustive keys
    == GAP oracle keys
```

### 验收门禁

- 三者按 index 完全一致；
- GAP 调用仅存在 test/gap_oracle；
- 没有复制 GAP 内部算法。

---

## 阶段 10：Schreier generators 和纯 Julia permutation output

### 目标

从完整 table 导出 subgroup words 和 generator actions。

### 文件

```text
src/Schreier.jl
test/unit/test_schreier.jl
```

### 实现任务

1. deterministic coset tree；
2. coset representatives；
3. Schreier words；
4. free reduction；
5. 删除空 words；
6. 去重和确定排序；
7. generator permutation vectors；
8. 纯 Julia action verifier。

### 测试

1. 每个 representative 将 row 1 送到对应 row；
2. 每个 Schreier word 固定 row 1；
3. tree-edge 空 generator 被删除；
4. relators 在 permutation action 中为 identity；
5. action transitive；
6. constraints 仍满足。

### 验收门禁

- 每个 table class 可导出 Schreier generators；
- 不依赖 OSCAR。

---

## 阶段 11：转换回 OSCAR SubFPGroup

### 目标

完成最终 OSCAR 生态互操作。

### 文件

```text
ext/ThreadedLowIndexOscarExt.jl
test/oscar/test_oscar_subgroup_conversion.jl
test/oscar/test_oscar_permutation_action.jl
```

### 实现任务

1. `word_to_oscar_element`；
2. empty-word identity；
3. `to_oscar_subgroup`；
4. 可选 `to_oscar_permutation_action`；
5. 不在搜索中自动转换全部结果。

### 测试

```julia
K, emb = to_oscar_subgroup(G, class)
@test index(Int, G, K) == subgroup_index(class)
```

另测：

- required generators 落在 K；
- empty Schreier list 对 trivial subgroup 正常；
- permutation vectors 与 OSCAR action convention 一致。

### 验收门禁

- 小例子可转换为 `SubFPGroup`；
- index 与 table degree 一致；
- OSCAR/GAP 不进入搜索热路径。

---

## 阶段 12：完整 required/excluded API 和约束 oracle

### 目标

把早期核心 constraint 支持完整暴露给 OSCAR API，并与两个 oracle 比较。

### 文件

```text
src/Results.jl 或 public API 文件
ext/ThreadedLowIndexOscarExt.jl
test/exhaustive/test_exhaustive_oracle.jl
test/gap_oracle/test_gap_oracle_constraints.jl
test/oscar/test_constraint_conversion.jl
```

### 实现任务

1. 纯 Julia public keywords；
2. OSCAR required/excluded element conversion；
3. required subgroup convenience API，可在元素 API 稳定后增加；
4. constrained GAP adapter；
5. returned rooted witness 满足 required；
6. excluded 无 fixed point；
7. identity normalization；
8. mismatch diagnostics。

### 测试

```text
search == pure Julia exhaustive oracle
search == GAP oracle
```

覆盖：

- 单 required；
- 多 required；
- 单 excluded；
- 多 excluded；
- required+excluded；
- impossible excluded identity；
- required identity；
- word/inverse metamorphic cases。

### 验收门禁

- constraints 在两个 oracle 下均一致；
- 返回 witness 本身满足 required；
- canonical dedup 不破坏 required witness。

---

## 阶段 13：高级 public API、Stats、Status 和 limits

### 目标

形成稳定单线程用户接口。

### 文件

```text
src/Results.jl
src/Stats.jl
src/ThreadedLowIndex.jl
test/unit/test_stats.jl
README.md
```

### 公开 API

```julia
low_index_table_classes(
    presentation::PresentationData,
    max_index::Integer;
    exact_index::Union{Nothing,Integer}=nothing,
    required_words=Word[],
    excluded_words=Word[],
    ntasks::Integer=1,
    verify_results::Bool=true,
    limits::SearchLimits=SearchLimits(),
)::LowIndexSearchResult
```

OSCAR：

```julia
threaded_low_index_subgroup_classes(
    G::Oscar.FPGroup,
    max_index::Integer;
    exact_index=nothing,
    required=[],
    excluded=[],
    ntasks::Integer=1,
    verify_results::Bool=true,
    limits::SearchLimits=SearchLimits(),
)::LowIndexSearchResult
```

在多线程阶段前，`ntasks != 1` 应明确报错或记录尚不支持，不得静默忽略。

### 实现任务

1. final result assembly；
2. immutable final stats；
3. completion status；
4. node limit；
5. deterministic sorting；
6. show/summary；
7. docstrings；
8. README 使用例子；
9. API input validation。

### 验收门禁

- 用户可通过一个入口完成 serial search；
- 部分搜索有 `complete=false`；
- stats 字段语义有文档；
- 所有 correctness tests 继续通过。

---

## 阶段 14：多线程 seed search

### 前置门禁

必须确认阶段 0–13 全部通过，尤其：

```text
serial == exhaustive == GAP
```

### 目标

实现 task-owned、seed-based 并行搜索。

### 文件

```text
src/ParallelSearch.jl
test/threading/test_seed_generation.jl
test/threading/test_thread_consistency.jl
test/threading/test_thread_determinism.jl
```

### 实现任务

1. deterministic seed expansion；
2. seed coverage tests；
3. `ntasks` validation；
4. task-owned collectors；
5. task-owned stats；
6. Channel 或 chunk work distribution；
7. fetch local results；
8. deterministic global merge；
9. serial path 保持可用；
10. stats aggregate；
11. 不用 `threadid()` 索引 state；
12. worker 禁止 OSCAR/GAP。

### 测试命令

至少：

```bash
julia --project -t 1 -e 'using Pkg; Pkg.test()'
julia --project -t 4 -e 'using Pkg; Pkg.test()'
```

### 一致性测试

```julia
@test result_serial_keys == result_parallel_keys
@test rooted_serializations_serial == rooted_serializations_parallel
```

对不同 ntasks 和重复运行检查。

### 验收门禁

- `ntasks=1` 与 `ntasks>1` 完全一致；
- 输出顺序确定；
- GAP oracle 仍一致；
- 没有共享可变 collector；
- 在至少一个非微型 benchmark 上观察到实际加速，若环境线程不足则诚实记录未验证。

---

## 阶段 15：Trail-based rollback 后端

### 目标

减少 copy-state 分配，同时保留 copy backend 作为 correctness reference。

### 文件

```text
src/CosetTables.jl
src/Search.jl
可能新增 src/Trail.jl
test/unit/test_trail.jl
benchmark/
```

### 建议结构

```julia
struct UndoRecord
    row::Int32
    col::Int32
    old_value::Int32
end

struct TrailMarker
    trail_length::Int
    nrows::Int
end
```

### 实现任务

1. 所有 table mutation 记录 trail；
2. marker；
3. rollback；
4. 新 row rollback；
5. inactive row 清洁不变量；
6. `backend=:copy`；
7. `backend=:trail`；
8. serial 和 threaded worker 各自拥有 trail；
9. 对两后端做全量结果比较。

### 验收门禁

```text
copy keys == trail keys == exhaustive keys == GAP keys
```

并且 allocations 有量化下降。

---

## 阶段 16：增量 propagation 和低风险剪枝

### 目标

在不改变搜索空间语义的前提下减少重复扫描。

### 优先顺序

1. forced-assignment queue；
2. relator/letter occurrence index；
3. 只重扫受影响 equations；
4. reusable scan buffers；
5. partial excluded rejection；
6. exact-index 基础 pruning；
7. canonical buffer reuse；
8. target ordering，仅改变顺序不改变 target 集合。

### Partial excluded rule

在 partial table 中，如果某 excluded word 从某 row 已完整追踪且回到该 row，可立即 contradiction。

如果路径不完整，不得推断通过或失败。

### 验收门禁

- 所有 key sets 不变；
- copy/reference backend 仍可回归；
- node count 或时间有可测改善；
- 每项优化单独提交/测试，便于定位回归。

---

## 阶段 17：高级剪枝、streaming 和可恢复搜索

### 目标

只在核心长期稳定后探索高级功能。

### 候选功能

1. partial canonical form；
2. lexicographic augmentation；
3. partial conjugacy pruning；
4. 新 branch heuristic；
5. adaptive seed splitting；
6. work stealing；
7. iterator/streaming result；
8. user cancellation；
9. max time；
10. save/restore seeds；
11. checkpoint metadata；
12. stable serialization format。

### 强制要求

任何 partial conjugacy pruning 必须：

1. 给出数学正确性说明；
2. 对小规模 exhaustive oracle 全量比较；
3. 对 GAP oracle 回归；
4. 提供关闭该剪枝的 reference 模式；
5. 证明不会因 required witness 语义错误删除类。

任何 branch heuristic 改变 first-undefined 规则时，必须重新证明 augmentation 完备性或改用能保证 canonical augmentation 的新框架。

---

## 阶段 18：Release hardening

### 目标

准备首个 correctness-oriented release。

### 实现任务

1. 全部文档更新；
2. API 稳定性审查；
3. error messages；
4. deterministic examples；
5. CI matrix；
6. core-only job；
7. Oscar integration job；
8. GAP oracle slow job；
9. thread matrix；
10. fixed-seed randomized tests；
11. benchmark baseline；
12. package layering check；
13. changelog；
14. 明确 known limitations；
15. license 由项目所有者明确决定，不由 Codex 擅自选择。

### 最终门禁

见下一节。

---

# 十九、首个 correctness release 验收标准

## 19.1 独立性

- `src/` 不依赖 OSCAR；
- `src/` 不依赖 GAP；
- `ext/` 不调用 GAP low-index search；
- GAP oracle 只在测试目录；
- 没有 GAP object 进入搜索状态；
- 文档说明独立重实现边界。

## 19.2 搜索正确性

- 每个输出通过独立 validator；
- 每个 action 完整且传递；
- relators 全部闭合；
- index 正确；
- required/excluded 正确；
- exact/max 语义正确。

## 19.3 共轭分类

- row relabeling key 不变；
- base reroot key 不变；
- 小规模 key equality 等价于显式 action isomorphism；
- 每个共轭类只返回一个结果；
- required rooted witness 保留；
- 结果顺序确定。

## 19.4 双 oracle

对固定测试集和小规模随机集：

```text
pure Julia serial search
    == pure Julia exhaustive permutation oracle
    == GAP oracle
```

按每个 exact index 比较。

## 19.5 OSCAR

- presentation 可提取；
- parent validation 正确；
- words 可转回 FPGroupElem；
- Schreier generators 可构造 SubFPGroup；
- subgroup index 与 table index 一致；
- permutation action 输出正确。

## 19.6 多线程

- serial/parallel key sets 相同；
- rooted witnesses 相同；
- 输出排序相同；
- 多次运行确定；
- worker state task-owned；
- GAP/OSCAR 不进入 worker；
- 至少一个合理例子有实际并行收益，或明确记录硬件环境无法验证。

## 19.7 终止状态

- 完整搜索 `complete=true`；
- limit/cancel 后 `complete=false`；
- 用户不会把部分结果误认为完整分类。

---

# 二十、推荐 CI 任务

## 20.1 Core-only

不加载 OSCAR：

```text
Words
PresentationData
CosetTables
Equations
Propagation
Validation
Serial Search
Canonical
Exhaustive Oracle
Schreier
```

## 20.2 OSCAR integration

```text
presentation extraction
constraints conversion
SubFPGroup conversion
permutation action
```

## 20.3 GAP oracle

单独 slow job：

```text
basic groups
constraints
per-index comparisons
```

## 20.4 Threads

至少：

```text
-t 1
-t 2
-t 4 或 auto
ntasks=1
ntasks>1
```

## 20.5 Random small presentations

- 使用固定 seeds；
- 失败时打印 seed；
- 随机测试不能替代固定回归测试；
- case guard 防止组合爆炸。

---

# 二十一、Benchmark 规范

正确性门禁全部通过后再开始主 benchmark。

记录：

```text
presentation
max_index
exact_index
required/excluded
backend
ntasks
Julia thread count
elapsed time
allocations
nodes
branch attempts
forced assignments
complete candidates
valid rooted tables
conjugacy classes
duplicates
seed count
```

比较：

```text
copy serial
trail serial
trail parallel
incremental propagation
```

不要把首次 JIT 编译时间混入 steady-state 主结果；同时可单独记录 time-to-first-result。

任何性能改动必须先验证：

```julia
@test optimized_keys == reference_keys
```

---

# 二十二、最终用户 API 示例

## 22.1 纯 Julia

```julia
using ThreadedLowIndex

P = PresentationData(
    2,
    [
        [1, 1],
        [2, 2, 2],
        [1, 2, 1, 2],
    ],
    ["a", "b"],
)

res = low_index_table_classes(
    P,
    8;
    ntasks=1,
)

@show length(res.classes)
@show res.status.complete
@show res.stats
```

## 22.2 OSCAR 基本搜索

```julia
using Oscar
using ThreadedLowIndex

F = free_group(:a, :b)
a, b = gens(F)

G, epi = quo(F, [
    a^2,
    b^3,
    (a * b)^5,
])

res = threaded_low_index_subgroup_classes(
    G,
    20;
    ntasks=Threads.nthreads(:default),
)
```

## 22.3 Exact index

```julia
res = threaded_low_index_subgroup_classes(
    G,
    20;
    exact_index=10,
    ntasks=Threads.nthreads(:default),
)
```

## 22.4 Required

必须传入 G 中的元素：

```julia
A, B = gens(G)

res = threaded_low_index_subgroup_classes(
    G,
    30;
    required=[A * B],
)
```

或：

```julia
res = threaded_low_index_subgroup_classes(
    G,
    30;
    required=[epi(a * b)],
)
```

不得直接传 `F` 中的 `a*b`。

## 22.5 Excluded

```julia
A, B = gens(G)

res = threaded_low_index_subgroup_classes(
    G,
    30;
    excluded=[A, B],
)
```

## 22.6 转 OSCAR subgroup

```julia
class = res.classes[1]
K, emb = to_oscar_subgroup(G, class)

@test index(Int, G, K) == subgroup_index(class)
```

## 22.7 置换向量

```julia
perms = generator_permutation_vectors(class)
```

其中：

```julia
perms[g][row]
```

表示：

```text
row ^ x_g
```

---

# 二十三、Codex 每阶段调用模板

第一次把本文件放入仓库，例如：

```text
docs/CODEX_DEVELOPMENT_PLAN.md
```

然后每次只发送类似指令。

## 执行阶段 0

```text
请阅读 docs/CODEX_DEVELOPMENT_PLAN.md。
只执行“阶段 0：项目骨架、边界文档和测试入口”。
不要开始阶段 1。
完成后运行本阶段测试，并按计划规定的阶段报告格式汇报。
```

## 执行任意阶段 N

```text
请阅读 docs/CODEX_DEVELOPMENT_PLAN.md，并检查仓库中前置阶段的实现与测试状态。
只执行“阶段 N：<阶段名称>”。
不要实现任何后续阶段功能。
当前阶段测试未通过时不要声称完成。
完成后运行相关测试和可行的 core regression tests，并按阶段报告格式汇报。
```

## 修复当前阶段

```text
继续处理阶段 N，不进入下一阶段。
先复现以下失败：
<粘贴失败输出>
定位根因并做最小修复。
不得删除、跳过或弱化失败测试。
修复后重新运行本阶段测试和相关回归测试，并按阶段报告格式汇报。
```

## 阶段审计

```text
不要新增功能。
审计阶段 0 到阶段 N 是否满足 docs/CODEX_DEVELOPMENT_PLAN.md 中的门禁。
重点检查：
1. src/ 是否纯 Julia；
2. 是否存在未验证的搜索不变量；
3. validator 是否独立于 propagation；
4. canonical key 与 rooted witness 是否分离；
5. 测试是否真的运行；
6. 是否提前实现了后续高风险优化。
只修复审计发现且属于已完成阶段范围的问题。
```

---

# 二十四、最重要的禁止提前事项

在 `serial search == exhaustive oracle == GAP oracle` 稳定之前，不得实现：

1. 多线程；
2. trail rollback；
3. incremental propagation；
4. partial conjugacy pruning；
5. 非 first-undefined branch heuristic；
6. streaming；
7. checkpoint/resume；
8. 用户中断；
9. 大规模 benchmark 宣传；
10. “性能已经优于 GAP”之类未经严谨测量的声明。

在 canonical key 完成前，不得做 GAP key-set 对照。

在独立 validator 完成前，不得接受搜索输出为正确结果。

在 rooted witness 语义完成前，不得发布 required API。

---

# 二十五、项目核心门禁总结

整个项目最关键的正确性等式是：

```text
independent complete-table validator passes every result
    &&
serial Julia search keys
    == pure Julia exhaustive permutation keys
    == GAP low-index subgroup keys
    &&
threaded Julia search results
    == serial Julia search results
```

所有比较必须：

1. 使用 canonical conjugacy keys；
2. 按 exact index 分桶；
3. 不依赖输出顺序；
4. mismatch 时提供 missing/extra diagnostics；
5. required 情况下保留实际满足 required 的 rooted witness。

只有该门禁长期稳定后，才进入高级性能和搜索过程共轭剪枝阶段。


---

# 二十六、允许参考的官方接口文档

以下资料只用于确认公开 API、作用方向和测试 oracle 语义，不用于复制 GAP 内部实现：

1. OSCAR finitely presented groups：
   https://docs.oscar-system.org/stable/Groups/fpgroup/
2. OSCAR subgroup API：
   https://docs.oscar-system.org/stable/Groups/subgroups/
3. Julia multi-threading：
   https://docs.julialang.org/en/v1/manual/multi-threading/
4. Julia thread/task API 与 task migration：
   https://docs.julialang.org/en/v1/base/multi-threading/
5. Julia package extensions：
   https://pkgdocs.julialang.org/dev/toml-files/
6. GAP finitely presented groups、coset tables 和 public low-index API：
   https://docs.gap-system.org/doc/ref/chap47.html

Codex 在实现 OSCAR/GAP 适配层前，必须根据当前安装版本核对实际公开方法签名。不得通过猜测 UUID、私有字段或未验证的内部名称完成适配。

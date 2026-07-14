# ThreadedLowIndex.jl

用于有限表示群低指标子群枚举的多线程 Julia 实现，并提供 Oscar 集成。

**版本：0.2.0 · Julia 1.10+ · MIT License**

## 1. 项目目的

GAP 中常用的公开接口 `LowIndexSubgroupsFpGroup` 以单线程方式执行低指标
子群枚举。对于搜索空间较大的有限表示群，这一步可能耗时很长，同时无法
充分利用多核 CPU。ThreadedLowIndex.jl 的核心目标，就是在不改变数学结果
的前提下，为这类计算提供可重复、线程安全的并行加速。

本项目是依据数学规范独立实现的纯 Julia 搜索器，运行时不会调用 GAP 的
低指标搜索代码。它采用确定性的 seed frontier 和 task-owned 搜索状态，能够
使用多个 Julia 线程并行搜索；同时保留串行、copy-state 和全量传播路径作为
正确性参考。核心功能包括：

- 指标上界和指定指标搜索；
- required/excluded 词约束；
- 确定性的子群共轭类、陪集表和统计结果；
- 纯 Julia Schreier 生成元及 `purejulia_shortgens`；
- 有界的 GAP 风格幂格式化，以及精确展开的兼容模式；
- trail/rollback、增量传播、受控停止和 checkpoint/resume；
- Oscar 有限表示群输入、Oscar 子群转换和 `shortgens`。

Oscar 支持位于可选扩展边界中：已经使用 Oscar 的用户可以直接传入
`Oscar.FPGroup`，不使用 Oscar 的用户则只需加载轻量的纯 Julia 核心。GAP
仅通过公开接口用于测试中的黑箱差分验证，详见
[`docs/INDEPENDENT_IMPLEMENTATION.md`](docs/INDEPENDENT_IMPLEMENTATION.md)。

## 2. 安装与使用

### 安装

ThreadedLowIndex.jl 目前尚未注册到 Julia General registry。克隆仓库后可直接
使用项目环境：

```bash
git clone https://github.com/qingshu-app/ThreadedLowIndex.jl.git
cd ThreadedLowIndex.jl
julia --project=. -e 'using Pkg; Pkg.instantiate()'
```

也可以在自己的 Julia 或 Jupyter 环境中开发安装：

```julia
using Pkg
Pkg.develop(path="/absolute/path/to/ThreadedLowIndex.jl")
using ThreadedLowIndex
```

仓库发布后也可以直接由 Julia 包管理器安装：

```julia
using Pkg
Pkg.add(url="https://github.com/qingshu-app/ThreadedLowIndex.jl")
```

Oscar 是可选依赖。需要 Oscar 接口时，在当前环境安装并同时加载：

```julia
using Pkg
Pkg.add(PackageSpec(name="Oscar", version="1.7"))

using Oscar
using ThreadedLowIndex
```

### 启用多线程

线程数必须在启动 Julia 时设置。例如使用 10 个线程：

```bash
julia -t 10 --project=.
```

从同一个 shell 启动 Jupyter Lab：

```bash
JULIA_NUM_THREADS=10 jupyter lab
```

在 Julia 或 notebook 中确认线程数：

```julia
Threads.nthreads(:default)  # 10
```

搜索时通常把 worker task 数设为可用线程数：

```julia
ntasks=Threads.nthreads(:default)
```

`ntasks` 是 Julia task 数，不会把一个单线程进程变成多线程进程。

### 纯 ThreadedLowIndex 示例

整数词使用有符号生成元编号：`1` 表示 `a`，`-1` 表示 `a^-1`，依此类推。
下面使用 10 个 worker task，只计算指标恰好为 4、并排除三个 torsion 词的
子群共轭类：

```julia
using ThreadedLowIndex

P = PresentationData(
    6,
    [
        [1, 1],          # a^2
        [6, 6],          # f^2
        [5, 5],          # e^2
        [-2, -6, -1],    # b^-1 * f^-1 * a^-1
        [-3, -5, 2],     # c^-1 * e^-1 * b
        [-4, -4, 3],     # d^-1 * d^-1 * c
    ],
    ["a", "b", "c", "d", "e", "f"],
)

torsion = [[1], [5], [6]]

result = low_index_table_classes(
    P,
    4;
    exact_index=4,
    excluded_words=torsion,
    ntasks=Threads.nthreads(:default),
    backend=:trail,
)

result.status.complete                 # true
length(result.classes)                 # 11
subgroup_index.(result.classes)        # 11 个 4

short_words = purejulia_shortgens(P, result.classes[1])
[word_to_string(word, P.gen_names) for word in short_words]
```

`word_to_string` 现在默认压缩完全相同的连续子块，例如 `(a*b)^3`。如需与
`0.1.0` 完全相同的逐字母显示，请使用
`word_to_string(word, names; compact=false)`。格式化不会改变
`purejulia_shortgens` 返回的整数词。

### Oscar 示例

同一个问题可以直接从 Oscar 的有限表示群计算：

```julia
using Oscar
using ThreadedLowIndex

F = free_group(:a, :b, :c, :d, :e, :f)
a, b, c, d, e, f = gens(F)

G, quotient_map = quo(
    F,
    [
        a^2,
        f^2,
        e^2,
        b^-1 * f^-1 * a^-1,
        c^-1 * e^-1 * b,
        d^-1 * d^-1 * c,
    ],
)

ga, gb, gc, gd, ge, gf = gens(G)

result = threaded_low_index_subgroup_classes(
    G,
    4;
    exact_index=4,
    excluded=[ga, ge, gf],
    ntasks=Threads.nthreads(:default),
    backend=:trail,
)

result.status.complete                 # true
length(result.classes)                 # 11

K, embedding = to_oscar_subgroup(G, result.classes[1])
shortgens(K)
```

`result.status.complete` 必须在使用结果前检查。设置 `SearchLimits`、取消搜索
或分段 checkpoint 时，结果可能是明确标记的不完整结果。

### 多线程加速结果

保留的独立 100-presentation 测试使用 10 个 Julia 线程和 10 个 worker task，
比较了纯 Julia 入口、Oscar 入口和 GAP 公共低指标枚举。该次测试共匹配
36,104 个子群共轭类，纯 Julia/Oscar payload 差异为 0，Julia/GAP canonical
key 差异为 0。

| 工作负载 | 纯 Julia | Oscar 入口 | GAP 公共枚举 |
|---|---:|---:|---:|
| 全部 100 个表示 | 3.503 s | 3.514 s | 24.327 s |
| 10 个高指标表示 | 3.420 s | 3.415 s | 24.239 s |

在这次环境和语料上，GAP 公共枚举时间分别是纯 Julia/Oscar 搜索时间的
6.944 倍和 6.922 倍；10 个高指标案例中分别为 7.088 倍和 7.099 倍。
90 个很小的常规案例则接近持平，因此这些数字是特定环境和工作负载的实测
结果，不是对任意有限表示群的加速保证。完整版本信息、计时边界和逐案例
结果见：

- [`test/large_validation/fresh_100_summary.md`](test/large_validation/fresh_100_summary.md)
- [`test/large_validation/fresh_100_results.tsv`](test/large_validation/fresh_100_results.tsv)
- [`test/large_validation/README.md`](test/large_validation/README.md)

### 详细文档

一般用户和底层研究者可以继续阅读：

- [`docs/USAGE_ZH.md`](docs/USAGE_ZH.md)：完整中文使用手册、参数和 API；
- [`docs/ALGORITHM.md`](docs/ALGORITHM.md)：搜索与 canonicalization 设计；
- [`docs/ORACLE_TESTING.md`](docs/ORACLE_TESTING.md)：exhaustive/GAP oracle；
- [`docs/KNOWN_LIMITATIONS.md`](docs/KNOWN_LIMITATIONS.md)：已知限制；
- [`docs/CHECKPOINT_FORMAT.md`](docs/CHECKPOINT_FORMAT.md)：稳定 checkpoint 格式。

## 3. AI 开发与正确性警告

> **本项目完全使用 ChatGPT/Codex 开发。** 项目代码、测试和文档均由
> ChatGPT/Codex 在用户指导下生成和迭代，目前没有经过独立的人类逐行代码
> 审计、形式化验证或同行评审。

项目已经进行了大量测试，包括纯 Julia exhaustive permutation oracle、GAP
公开接口差分测试、Oscar 集成测试、随机测试、串行/并行确定性测试，以及
200-presentation 和独立 100-presentation 大型验证。目前保留的测试结果中
没有发现数学结果错误，但测试通过不等于证明正确，也不能覆盖所有有限表示
群、约束、指标、平台和资源条件。

因此：

- 本项目不保证计算结果一定正确；
- 重要的研究结论应使用 GAP、独立实现或人工数学方法再次核验；
- 不应在未经独立验证的情况下用于安全关键、生产关键或不可逆决策；
- 如果不能接受 AI 生成实现及其剩余风险，请不要使用本项目。

项目按 [MIT License](LICENSE) 发布；许可证中的 “AS IS” 条款同样明确不提供
任何明示或默示担保。

---

[English README](README.md) ·
[中文使用手册](docs/USAGE_ZH.md) ·
[English User Manual](docs/USAGE_EN.md) ·
[中文 README](README_ZH.md)

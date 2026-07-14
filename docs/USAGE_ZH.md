# ThreadedLowIndex 中文使用手册

本文档先讲怎样计算，再讲参数，最后才列出面向算法研究者的底层 API。

如果只想使用程序，阅读第 1～5 节即可。第 7 节以后主要供测试、调试、
算法研究和二次开发使用。

ThreadedLowIndex 有两种入口：

| 入口 | 群的输入 | 约束的输入 | 搜索结果 |
|---|---|---|---|
| 纯 ThreadedLowIndex | `PresentationData` 和整数词 | `Vector{Int}` | 纯 Julia 陪集表类 |
| Oscar 版本 | `Oscar.FPGroup` 和群元素 | `Oscar.FPGroupElem` | 同样的纯 Julia 陪集表类 |

两种入口调用同一个搜索内核。Oscar 只负责有限表示和元素的边界转换；
需要 Oscar 子群时，再显式调用 `to_oscar_subgroup`。

## 1. 纯 ThreadedLowIndex：马上开始使用

### 1.1 最小示例：循环群 C2

纯 Julia 版本只需要加载 ThreadedLowIndex：

```julia
using ThreadedLowIndex

# C2 = <a | a^2 = 1>
P = PresentationData(
    1,
    [[1, 1]],
    ["a"],
)

# 计算指标不超过 2 的全部子群共轭类
result = low_index_table_classes(P, 2; ntasks=1)

result.status.complete          # true
result.status.reason            # :completed
length(result.classes)          # 2
subgroup_index.(result.classes) # [1, 2]
```

第二个位置参数是 `max_index`。没有写 `exact_index` 时，程序计算所有
指标不超过该上界的子群共轭类。

### 1.2 只计算指定指标

只计算 C2 中指标恰好为 2 的子群：

```julia
exact_two = low_index_table_classes(
    P,
    2;
    exact_index=2,
    ntasks=1,
)

subgroup_index.(exact_two.classes) # [2]
```

`max_index=8` 与 `exact_index=8` 不是一回事：

```julia
# 指标 1 到 8
all_up_to_eight = low_index_table_classes(P, 8)

# 只要指标 8
only_eight = low_index_table_classes(P, 8; exact_index=8)
```

### 1.3 整数词怎样表示

若生成元依次为 `a,b,c,...`，则：

| 数学词 | 纯 Julia 输入 |
|---|---|
| `a` | `[1]` |
| `a^-1` | `[-1]` |
| `b` | `[2]` |
| `a*b^-1*a` | `[1, -2, 1]` |
| 单位元 | `Int[]` |

数组从左到右就是乘法顺序。`0` 不是合法字母。

### 1.4 示例：C2 × C3

```julia
using ThreadedLowIndex

# <a,b | a^2, b^3, a*b*a^-1*b^-1>
P23 = PresentationData(
    2,
    [
        [1, 1],
        [2, 2, 2],
        [1, 2, -1, -2],
    ],
    ["a", "b"],
)

all_classes = low_index_table_classes(P23, 6; ntasks=1)
exact_three = low_index_table_classes(
    P23,
    3;
    exact_index=3,
    ntasks=1,
)

all_classes.status.complete
subgroup_index.(all_classes.classes)  # [1, 2, 3, 6]
subgroup_index.(exact_three.classes)  # [3]
```

`PresentationData` 中的每个关系词都表示“该词等于单位元”。构造函数会
复制输入、自由约简、删除空关系和完全相同的重复关系，但不会自动做
Tietze 变换。

### 1.5 示例：六生成元与 torsion/excluded 约束

下面对应此前的 GAP 示例：

```julia
using ThreadedLowIndex

names = ["a", "b", "c", "d", "e", "f"]

P6 = PresentationData(
    6,
    [
        [1, 1],          # a^2
        [6, 6],          # f^2
        [5, 5],          # e^2
        [-2, -6, -1],    # b^-1*f^-1*a^-1
        [-3, -5, 2],     # c^-1*e^-1*b
        [-4, -4, 3],     # d^-1*d^-1*c
    ],
    names,
)

torsion = [
    [1],                 # a
    [5],                 # e
    [6],                 # f
]

result = low_index_table_classes(
    P6,
    4;
    excluded_words=torsion,
    ntasks=4,
    backend=:trail,
)

result.status.complete          # true
length(result.classes)          # 11
subgroup_index.(result.classes) # 11 个 4
```

只计算指标 8 时：

```julia
result8 = low_index_table_classes(
    P6,
    8;
    exact_index=8,
    excluded_words=torsion,
    ntasks=Threads.nthreads(:default),
    backend=:trail,
)
```

### 1.6 示例：required 与 excluded 同时使用

在自由循环群 `<a>` 中寻找指标 3 的子群。要求 `a^3` 属于子群，同时
要求 `a` 在整个陪集作用上没有不动点：

```julia
Pz = PresentationData(1, [], ["a"])

constrained = low_index_table_classes(
    Pz,
    3;
    exact_index=3,
    required_words=[[1, 1, 1]],
    excluded_words=[[1]],
    ntasks=1,
)

constrained.status.complete
length(constrained.classes) # 1
```

数学含义是：

- `required_words=[w...]`：每个 `w` 必须固定根陪集，即 `w ∈ H`；
- `excluded_words=[w...]`：每个 `w` 在所有陪集上都不得有不动点。

后者比“只要求 `w ∉ H`”更强；它同时排除了 `w` 落入 `H` 的任意共轭。

### 1.7 遍历结果并生成可读的词

```julia
for (i, class) in enumerate(result.classes)
    println("class $i, index = ", subgroup_index(class))

    raw_words = schreier_generators(class)
    short_words = purejulia_shortgens(P6, class)

    println("raw   = ", word_to_string.(raw_words, Ref(names)))
    println("short = ", word_to_string.(short_words, Ref(names)))
end
```

`schreier_generators` 给出确定且正确的原始 Schreier 词；
`purejulia_shortgens` 在纯 Julia 中进行 Tietze/Nielsen 短化。短化保持生成
子群不变，但不是全局最短性的证明。

### 1.8 串行与并行结果比较

```julia
serial = low_index_table_classes(
    P6,
    4;
    excluded_words=torsion,
    ntasks=1,
)

threaded = low_index_table_classes(
    P6,
    4;
    excluded_words=torsion,
    ntasks=4,
)

signature(r) = [
    (class.canonical_key, serialize_table_row_major(class.table))
    for class in r.classes
]

signature(serial) == signature(threaded) # true
```

类顺序、canonical key 和保存的 rooted witness 都是确定的。

### 1.9 批量计算多个有限表示

```julia
jobs = [
    ("C2", PresentationData(1, [[1, 1]], ["a"]), 2),
    ("C3", PresentationData(1, [[1, 1, 1]], ["a"]), 3),
    ("C2xC3", P23, 6),
]

for (name, presentation, bound) in jobs
    r = low_index_table_classes(
        presentation,
        bound;
        ntasks=Threads.nthreads(:default),
    )
    println(
        name,
        ": complete=", r.status.complete,
        ", classes=", length(r.classes),
    )
end
```

## 2. Oscar 版本：马上开始使用

### 2.1 从 Oscar 有限表示群直接搜索

```julia
using Oscar
using ThreadedLowIndex

F = free_group(:a, :b, :c, :d, :e, :f)
a, b, c, d, e, f = gens(F)

G, projection = quo(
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
    excluded=[ga, ge, gf],
    ntasks=4,
    backend=:trail,
)

result.status.complete # true
length(result.classes) # 11
```

`quo` 返回 `(G, projection)`：`G` 是商群，`projection` 是 `F -> G` 的自然
同态。不需要同态时可以写 `G, _ = quo(...)`。

约束元素必须来自 `G`，不能把自由群 `F` 中的 `a,e,f` 直接传给搜索。

### 2.2 Oscar 的另一种同名入口

以下两种写法等价：

```julia
r1 = threaded_low_index_subgroup_classes(
    G,
    4;
    excluded=[ga, ge, gf],
)

r2 = low_index_table_classes(
    G,
    4;
    excluded=[ga, ge, gf],
)
```

两者都返回 `LowIndexSearchResult`，不是 Oscar 子群数组。

### 2.3 Oscar 中只计算指定指标

```julia
result8 = threaded_low_index_subgroup_classes(
    G,
    8;
    exact_index=8,
    excluded=[ga, ge, gf],
    ntasks=Threads.nthreads(:default),
    backend=:trail,
)
```

### 2.4 Oscar 中使用 required 和 excluded

Oscar 入口直接接受 `G` 中的元素：

```julia
constrained = threaded_low_index_subgroup_classes(
    G,
    4;
    required=[gb],
    excluded=[ga, ge, gf],
    ntasks=1,
)
```

纯 Julia 参数名是 `required_words` / `excluded_words`；Oscar 参数名是
`required` / `excluded`。

### 2.5 把一个结果转换为 Oscar 子群

```julia
class = result.classes[1]
K, embedding = to_oscar_subgroup(G, class)

gens(K)
```

- `K` 是 `G` 的 Oscar 子群；
- `embedding` 是 `K -> G` 的嵌入同态；
- 若 `k ∈ K`，则 `embedding(k)` 是环境群 `G` 中的元素。

例如：

```julia
raw = gens(K)
ambient_first = embedding(raw[1])
```

原始 `gens(K)` 可能有很多 Schreier 生成元，这不表示子群算错了。

### 2.6 一次转换全部结果

```julia
subgroups_and_embeddings = [
    to_oscar_subgroup(G, class)
    for class in result.classes
]

subgroups = first.(subgroups_and_embeddings)
embeddings = last.(subgroups_and_embeddings)
```

### 2.7 Oscar 中取得短生成元

```julia
short_generators = shortgens(K)

length(gens(K))
length(short_generators)
short_generators
```

`shortgens(K)` 返回与环境群相等的 FPGroup 中的干净元素，不带
`<[...]|word>` 形式的内部展示包装。它使用 Oscar 的公开有限表示/Tietze
功能和可逆 Nielsen 短化，但同样不证明全局最优。

Oscar 在化简往返中可能重建一个相等但对象 identity 不同的群包装，所以
应检查 `==`：

```julia
Oscar.parent(short_generators[1]) == G
```

不要依赖 `=== G`。

### 2.8 Oscar 元素与纯 Julia 整数词互转

```julia
P_from_G = presentation_data(G)

word = word_from_oscar_element(G, ga * gb^-1)
# [1, -2]

element = word_to_oscar_element(G, [1, -2])
# ga * gb^-1
```

`word_from_oscar_element` 要求元素的 parent 与 `G` 是同一个对象。若元素
来自自由群，先用自然同态：

```julia
element_in_G = projection(a * b^-1)
word = word_from_oscar_element(G, element_in_G)
```

若 `shortgens` 返回的元素 parent 只与原 `G` 相等而非同一，可在原始 `G`
上重建：

```julia
x = short_generators[1]
x_in_original_G = word_to_oscar_element(G, Int.(Oscar.letters(x)))
word = word_from_oscar_element(G, x_in_original_G)
```

### 2.9 Oscar 批量短化

```julia
for (i, class) in enumerate(result.classes)
    K, _ = to_oscar_subgroup(G, class)
    println("class $i: ", shortgens(K))
end
```

## 3. 计算参数：两种入口都应该理解

### 3.1 两个主入口的完整形状

纯 Julia：

```julia
low_index_table_classes(
    P,
    max_index;
    exact_index=nothing,
    required_words=Word[],
    excluded_words=Word[],
    ntasks=Threads.nthreads(:default),
    backend=:trail,
    incremental=true,
    verify_results=true,
    limits=SearchLimits(),
    cancellation_token=nothing,
    on_class=nothing,
)
```

Oscar：

```julia
threaded_low_index_subgroup_classes(
    G,
    max_index;
    exact_index=nothing,
    required=Oscar.FPGroupElem[],
    excluded=Oscar.FPGroupElem[],
    ntasks=Threads.nthreads(:default),
    backend=:trail,
    incremental=true,
    verify_results=true,
    limits=SearchLimits(),
    cancellation_token=nothing,
    on_class=nothing,
)
```

Oscar 的 `low_index_table_classes(G, ...)` overload 使用同一组 Oscar 参数。

### 3.2 参数总表

| 参数 | 默认值 | 作用 |
|---|---|---|
| `max_index` | 必填 | 无 `exact_index` 时是指标上界 |
| `exact_index` | `nothing` | 只保留指定指标 |
| `required_words` | 空 | 纯 Julia：必须固定根陪集的整数词 |
| `excluded_words` | 空 | 纯 Julia：在所有陪集上不得有不动点的整数词 |
| `required` | 空 | Oscar：必须固定根陪集的 `G` 中元素 |
| `excluded` | 空 | Oscar：在所有陪集上不得有不动点的 `G` 中元素 |
| `ntasks` | 当前 default 线程数 | worker task 数，不是线程数 |
| `backend` | `:trail` | `:trail` 回滚复用；`:copy` 分支复制 |
| `incremental` | `true` | 增量传播；`false` 为全量重扫参考 |
| `verify_results` | `true` | 汇总后独立复核全部结果 |
| `limits` | 无限制 | 节点数、类数和墙钟时间限制 |
| `cancellation_token` | `nothing` | 协作取消标志 |
| `on_class` | `nothing` | 每发现新 canonical key 的同步回调 |

### 3.3 `max_index`、Int64、Int32 与资源安全

`max_index` 的输入类型是任意 Julia `Integer`。它会安全归一化为平台
`Int`；在 WSL 和通常的 64 位 Julia 中，`Int === Int64`。因此以下都可以：

```julia
SearchProblem(P, Int32(8))
SearchProblem(P, Int64(8))
SearchProblem(P, big(8))
```

真正使用 `Int32` 的是陪集表中的行号：

```julia
Coset === Int32
```

这样每个表项只占 4 字节。将所有表、trail、seed、canonical key 和结果
无条件改成 `Int64` 会让核心表存储翻倍，并降低缓存效率，却不能让几十亿
指标的穷举搜索变得现实。因此程序保留紧凑 `Int32` 陪集后端。

当前支持的最大指标上限是：

```julia
typemax(Int32) # 2_147_483_647
```

超过该值时，程序会先发出资源警告，然后在任何陪集表分配之前抛出
`ArgumentError`；不会发生静默截断、`Int32` 回绕或巨量表分配：

```julia
too_large = Int64(typemax(Int32)) + 1
SearchProblem(P, too_large)
# warning，然后 ArgumentError
```

即使没有超过 `Int32`，很大的指标仍可能无法实际完成。程序在以下情况
发出大搜索警告：

- `max_index >= 1_000_000`；或
- 单张基础陪集表的估算存储达到 256 MiB。

一张基础表的最低存储约为：

```text
max_index * (2 * 生成元数) * 4 字节
```

实际搜索还会使用 trail/copy 状态、传播工作区、seed、结果表和 canonical
key；多个 task 也可能同时持有状态。因此警告中的单表估算不是总内存上限。

### 3.4 `exact_index`

`exact_index` 必须满足：

```text
1 <= exact_index <= max_index
```

它不是另一个搜索上界，而是结果指标的精确要求。传入 `Bool`、浮点数、
负数或超出上界的值会明确抛出 `ArgumentError`。

### 3.5 required/excluded 的差别

设根陪集对应子群 `H`：

- required：词固定根，即属于 `H`；
- excluded：词在整个传递作用中没有任何不动点。

空 required 词会被忽略。空 excluded 词代表单位元，而单位元总有不动点，
所以问题会被标为 `impossible` 并返回完整的空结果。

### 3.6 `ntasks` 与 Julia 线程数

`ntasks` 是搜索 worker task 数。真正可并行的 CPU 线程数由 Julia 进程
启动时决定。

WSL 终端中启动 4 线程：

```bash
julia -t 4
```

从同一个 WSL shell 启动 Jupyter Lab，并让 kernel 继承 4 个 Julia 线程：

```bash
JULIA_NUM_THREADS=4 jupyter lab
```

Notebook 中检查：

```julia
Threads.nthreads(:default)
```

如果 kernel 已经以单线程启动，在 notebook 单元格里不能把它改成 4 线程；
需要重启 kernel。

`ntasks=10` 可以运行在 4 个线程上，但表示 10 个 task 共享 4 个线程，不是
10 个 CPU 线程。

当前并行模型是：

1. 主线程先生成确定性的 seed frontier；
2. seed 按固定 round-robin 规则静态分成 `ntasks` 个 chunk；
3. 程序一次性用 `Threads.@spawn` 创建这些 Julia Task；
4. Julia 自己的 default thread pool 调度 task，让空闲线程取得可运行 task；
5. 每个 task 顺序完成自己的 chunk，并拥有独立状态、trail、collector 和统计；
6. 全部 task 结束后，主线程按确定规则串行合并结果。

因此这些 task 会同时进入 Julia 调度器，但不会全部同时占用 CPU；同一时刻
真正执行的数量受 Julia 线程数限制。ThreadedLowIndex 当前没有额外实现
work stealing，也不会让一个已经完成 chunk 的 worker 去领取另一个 worker
尚未完成的 seed。

`ntasks > 4096` 现在只发出资源警告，不再拒绝。只要数值能安全装入平台
`Int`（64 位 WSL 中为 `Int64`）且派生容量不发生整数溢出，程序就会继续
执行。这允许大型机器自行选择更大的 task 数，但警告并不意味着创建数十亿
个 Julia Task 会变得可行。

### 3.7 `backend=:trail` 与 `backend=:copy`

`backend=:trail`：

- 每个 worker 复用一张可变陪集表；
- 修改写入 task 自有的 undo trail；
- 分支返回时回滚；
- 是日常计算的推荐值。

`backend=:copy`：

- 每个 DFS 分支复制状态；
- 更容易作为独立正确性参考；
- 通常分配更多、速度更慢。

两者应返回完全相同的 canonical keys、rooted witnesses 和结构统计。

### 3.8 `incremental`

```julia
incremental=true  # 默认，工作队列增量传播
incremental=false # 全量重扫参考实现
```

日常使用保持 `true`。`false` 主要用于回归验证和算法研究。

### 3.9 `verify_results`

默认 `true` 会在搜索汇总完成后，用独立完整表验证器再次检查每个结果。

```julia
verify_results=true
```

除非正在进行可信的性能测量，不建议关闭。

### 3.10 `SearchLimits`

限制只支持 `ntasks=1`，以保证部分结果确定：

```julia
partial = low_index_table_classes(
    P6,
    10;
    ntasks=1,
    limits=SearchLimits(
        max_nodes=100_000,
        max_classes=500,
        max_time=10.0,
    ),
)

partial.status.complete
partial.status.reason
```

参数接受 `Int8/Int32/Int64/BigInt` 等可安全装入平台 `Int` 的整数。超出范围
会抛出 `ArgumentError`，不会在转换时回绕。极大 `max_time` 也会在转换为
纳秒 deadline 前安全拒绝。

### 3.11 回调与取消

```julia
seen = LowIndexTableClass[]

partial = low_index_table_classes(
    P6,
    8;
    ntasks=1,
    limits=SearchLimits(max_classes=20),
    on_class=class -> push!(seen, class),
)
```

回调同步执行，并获得一个独立 owned copy。

取消：

```julia
token = SearchCancellationToken()

# 可由另一个线程、UI 或控制逻辑调用
cancel!(token)
is_cancelled(token) # true

partial = low_index_table_classes(
    P6,
    8;
    ntasks=1,
    cancellation_token=token,
)
```

### 3.12 checkpoint 与恢复

```julia
checkpoint = create_search_checkpoint(
    P6,
    10;
    seed_target=32,
    excluded_words=torsion,
)

partial = resume_search(
    checkpoint;
    max_seeds=4,
    backend=:trail,
)

write_search_checkpoint("search.tlix", checkpoint)

restored = read_search_checkpoint("search.tlix")
final_result = resume_search(restored)
```

checkpoint 读取器会在数组分配前验证行数、列数、计数乘法和剩余 payload，
损坏文件中的伪造巨型尺寸不会直接触发巨量矩阵分配。

### 3.13 推荐配置

日常纯 Julia：

```julia
result = low_index_table_classes(
    P,
    8;
    ntasks=Threads.nthreads(:default),
    backend=:trail,
    incremental=true,
    verify_results=true,
)
```

日常 Oscar：

```julia
result = threaded_low_index_subgroup_classes(
    G,
    8;
    ntasks=Threads.nthreads(:default),
    backend=:trail,
    incremental=true,
    verify_results=true,
)
```

正确性参考：

```julia
reference = low_index_table_classes(
    P,
    8;
    ntasks=1,
    backend=:copy,
    incremental=false,
)
```

## 4. 一般用户怎样读取结果

### 4.1 完整性状态必须检查

```julia
result.status.complete
result.status.reason
```

只有 `complete == true` 且 `reason == :completed` 才表示搜索门禁完整通过。
受节点、类数、时间或取消限制的结果只是部分结果。

### 4.2 类数组与顺序

```julia
result.classes
result.stats
result.status
```

结果对象可以直接迭代：

```julia
for class in result
    println(subgroup_index(class))
end
```

它没有定义 `result[i]`；索引请写：

```julia
class = result.classes[i]
```

类顺序固定为 `(subgroup_index, canonical_key)`。

### 4.3 每个类包含什么

```julia
class.table
class.canonical_key
subgroup_index(class)
ThreadedLowIndex.number_of_generators(class)
```

`number_of_generators(class)` 是环境有限表示的生成元数，不是子群的最少
生成元数。Oscar 也导出同名函数；两包同时加载时应加模块前缀。

请把 `class.table` 和 `class.canonical_key.data` 当作只读数据。

### 4.4 纯 Julia 短生成元

```julia
short_words = purejulia_shortgens(P, class)
word_to_string.(short_words, Ref(P.gen_names))
```

快速成员检查：

```julia
all(
    trace_complete_word(class.table, 1, word) == 1
    for word in short_words
)
```

这只检查每个词属于子群；项目完整测试使用双向子群包含判定验证生成子群
相等。

### 4.5 Oscar 子群与短生成元

```julia
K, embedding = to_oscar_subgroup(G, class)
raw = gens(K)
short = shortgens(K)
```

`embedding` 只用于把 `K` 内部元素映回环境群。`shortgens(K)` 已经返回环境
FPGroup 中的元素。

## 5. WSL、Jupyter 与加载方式

本节不依赖任何固定用户名或机器路径。以下假设仓库克隆到当前用户的
`~/ThreadedLowIndex`；如果放在别处，请替换为自己的仓库路径。

在仓库环境中直接启动 Julia：

```bash
cd ~/ThreadedLowIndex
julia --project=.
```

然后可以直接加载：

```julia
using ThreadedLowIndex
```

如果希望从 Jupyter 的默认 Julia 环境加载这个尚未注册的本地包，只需做
一次开发安装：

```julia
using Pkg
Pkg.develop(path=joinpath(homedir(), "ThreadedLowIndex"))
using ThreadedLowIndex
```

检查实际加载路径：

```julia
pathof(ThreadedLowIndex)
```

如果使用未注册的临时副本，也可以：

```julia
include(joinpath(homedir(), "ThreadedLowIndex", "src", "ThreadedLowIndex.jl"))
using .ThreadedLowIndex
```

正常使用推荐包加载方式 `using ThreadedLowIndex`，因为它可以自动加载 Oscar
扩展。直接 `include` 只适合临时纯 Julia 试用，不会走 Julia 包扩展的正常
加载流程。

## 6. 常见错误

### 6.1 关键字之间漏逗号

错误：

```julia
low_index_table_classes(
    P,
    8;
    exact_index=8
    excluded_words=torsion,
)
```

正确：

```julia
low_index_table_classes(
    P,
    8;
    exact_index=8,
    excluded_words=torsion,
)
```

### 6.2 Oscar 约束来自错误 parent

错误：

```julia
excluded=[a, e, f] # 这些是 F 中的元素
```

正确：

```julia
ga, gb, gc, gd, ge, gf = gens(G)
excluded=[ga, ge, gf]
```

### 6.3 把 task 数当成线程数

`ntasks=10` 不会把单线程 kernel 变成 10 线程。先用 `julia -t 4` 启动，
再设置 `ntasks`。

### 6.4 忘记检查完整性

任何使用 `limits` 或取消的代码都必须检查：

```julia
result.status.complete
result.status.reason
```

### 6.5 认为 `gens(K)` 已经最短

`gens(K)` 是正确的原始子群生成元，不保证短。请使用：

```julia
shortgens(K)
```

### 6.6 把很大的 `max_index` 当成普通数组大小

低指标搜索的复杂度主要来自组合搜索树，不只是陪集表的行数。即使单张表
能装进内存，也不代表搜索能在合理时间完成。看到资源警告时，应先用较小
指标、`SearchLimits` 和 checkpoint 试算。

---

以下内容主要供底层研究、测试和二次开发使用。

## 7. 高层 API 详细参考

### 7.1 `PresentationData`

```julia
PresentationData(ngens, relators, gen_names)
```

字段：

```julia
ngens::Int
relators::Vector{Word}
gen_names::Vector{String}
```

`ngens` 接受可安全装入平台 `Int` 的整数计数；`Bool`、负数和溢出值会被
拒绝。关系词会复制、验证、自由约简并去除完全重复项。

### 7.2 `SearchProblem`

```julia
SearchProblem(
    presentation,
    max_index;
    exact_index=nothing,
    required_words=Word[],
    excluded_words=Word[],
)
```

字段：

```julia
presentation::PresentationData
max_index::Int
exact_index::Union{Nothing,Int}
required_words::Vector{Word}
excluded_words::Vector{Word}
impossible::Bool
```

注意在 64 位 Julia 中字段 `Int` 就是 `Int64`。`max_index` 的 `Int32` 上限
来自紧凑陪集编号后端，不是该字段的 Julia 类型。

### 7.3 `low_index_table_classes`

纯 Julia signature：

```julia
low_index_table_classes(
    presentation::PresentationData,
    max_index::Integer;
    exact_index=nothing,
    required_words=Word[],
    excluded_words=Word[],
    ntasks=Threads.nthreads(:default),
    backend=:trail,
    incremental=true,
    verify_results=true,
    limits=SearchLimits(),
    cancellation_token=nothing,
    on_class=nothing,
)::LowIndexSearchResult
```

Oscar overload 使用 `required` / `excluded` 群元素，其余参数语义一致。

### 7.4 `threaded_low_index_subgroup_classes`

```julia
threaded_low_index_subgroup_classes(
    G::Oscar.FPGroup,
    max_index::Integer;
    kwargs...,
)::LowIndexSearchResult
```

名称中的 `threaded` 不强制并行；`ntasks=1` 仍是串行。

### 7.5 `LowIndexSearchResult`

字段：

```julia
classes::Vector{LowIndexTableClass}
stats::LowIndexStats
status::SearchStatus
```

支持 `length` 和迭代，不支持直接 `result[i]`。

### 7.6 `LowIndexTableClass`

字段：

```julia
table::Matrix{Coset}
canonical_key::CanonicalKey
```

公共构造函数会检查 rooted-standard numbering，并重新计算 canonical key。

### 7.7 `SearchStatus`

```julia
SearchStatus(complete, reason)
```

稳定 reason：

```text
:completed
:node_limit
:class_limit
:time_limit
:cancelled
:checkpointed
```

`complete` 当且仅当 `reason == :completed`。

### 7.8 `LowIndexStats`

主要字段：

```text
nodes_visited
branch_attempts
assignments
forced_assignments
complete_candidates
valid_rooted_tables
conjugacy_classes_found
duplicates_removed
assignment_conflicts
relator_contradictions
required_contradictions
excluded_rejections
index_rejections
canonicalizations
max_depth
peak_nrows
seed_count
worker_tasks
julia_threads_available
elapsed_seconds
```

计数器使用平台 `Int`；在 64 位 Julia 中为 `Int64`。

### 7.9 `SearchLimits`

```julia
SearchLimits(
    ;
    max_nodes=nothing,
    max_classes=nothing,
    max_time=nothing,
)
```

`max_nodes` 与 `max_classes` 接受各种 `Integer`，安全归一化到 `Int`。
`max_time` 必须是有限非负实数。

### 7.10 取消 API

```julia
token = SearchCancellationToken()
cancel!(token)
is_cancelled(token)::Bool
```

内部使用 `Threads.Atomic{Bool}`。

## 8. 词 API

### 8.1 类型

```julia
const Letter = Int
const Word = Vector{Letter}
```

### 8.2 函数

| API | 作用 |
|---|---|
| `inverse_letter(letter)` | 生成元字母取逆 |
| `inverse_word(word)` | 反序并逐字母取逆 |
| `free_reduce(word)` | 消去相邻逆元 |
| `multiply_words(left, right)` | 拼接后自由约简 |
| `validate_word(word, ngens)` | 验证字母范围 |
| `word_to_string(word, names; compact=true)` | 格式化为可读字符串，默认使用有界幂压缩 |

这些函数不修改输入词。无法装入平台 `Int`、为零或无法安全取负的字母会
抛出 `ArgumentError`。

### 8.3 紧凑与展开显示

```julia
names = ["g1", "g3", "g4"]
word = [3, 1, 3, 1, 2, 3, -2, -1, -2, -1, -3]
word_to_string(word, names)
# "(g4*g1)^2*g3*g4*(g3^-1*g1^-1)^2*g4^-1"
word_to_string(word, names; compact=false)
# "g4*g1*g4*g1*g3*g4*g3^-1*g1^-1*g3^-1*g1^-1*g4^-1"
```

默认的 `compact=true` 只压缩逐字母完全相同的连续整数子词。它不会使用
presentation relator、交换、自由约简、循环移位或共轭，因此展开后会逐字母
还原输入词。紧凑字符串的 UTF-8 字节数绝不会大于展开形式。空词仍为 `1`；
重复的正字母或逆字母写成 `g1^3` 或 `g1^-3`；多字母底词写成
`(g1*g3)^k`。

长度不超过 64 时，格式化使用基于 LCP 的精确区间动态规划，时间为
`O(n^3)`、工作内存为 `O(n^2)`。更长的词从左到右扫描，并且只考虑周期
`1:16`。长词路径每个扫描位置最多执行 136 次候选比较，再加上延伸并消费
匹配块的比较，因此时间为 `O(n + S)`；除最终的 `S` 字节字符串外，工作
内存为常数。所以底词长度大于 16 的重复块允许保持展开形式。若需要与
`0.1.0` 完全相同的逐字母输出及原有异常行为，请设置 `compact=false`。

这只是显示层变化：`purejulia_shortgens` 返回的有符号整数词、顺序和长度
都完全不变。

## 9. 陪集表与 trail API

### 9.1 `Coset`

```julia
const Coset = Int32
```

`0` 表示未知表项；活动陪集使用正整数。保持 `Int32` 是有意的紧凑存储
设计。

### 9.2 列编号

列顺序固定为：

```text
x1, x1^-1, x2, x2^-1, ...
```

```julia
col(1)              # 1
col(-1)             # 2
col(2)              # 3
invcol(3)           # 4
letter_from_col(4)  # -2
```

`col`、`invcol` 和 `letter_from_col` 会检查零、负列和整数溢出。

### 9.3 `SearchState`

```julia
state = SearchState(max_index, ngens)
```

字段：

```julia
table::Matrix{Coset}
nrows::Int
```

构造函数在分配前检查：

- `max_index` 正数且不超过紧凑 Coset 上限；
- `2*ngens` 可安全表示并可写入 trail column；
- 行数乘列数和字节数不溢出平台 `Int`；
- 大请求发出资源警告。

### 9.4 表操作

```julia
lookup(state, row, letter)
assign_existing!(state, row, letter, target)
create_and_assign!(state, row, letter, max_index)
copy_state(state)
first_undefined(state)
active_table_view(state)
active_table_copy(state)
```

`active_table_view` 是可变 view；`active_table_copy` 是独立矩阵。

### 9.5 `AssignmentStatus`

```text
AssignmentUnchanged
AssignmentApplied
AssignmentConflict
AssignmentIndexLimit
```

类型为 `AssignmentStatus::UInt8` enum。

### 9.6 trail 类型与函数

```julia
UndoRecord(row::Int32, col::Int32, old_value::Int32)
TrailMarker(trail_length::Int, nrows::Int)
Trail(records::Vector{UndoRecord})
```

```julia
trail = Trail()
marker = mark_trail(state, trail)
create_and_assign!(state, trail, 1, 1, 3)
rollback!(state, trail, marker)
```

trail 的 eager capacity hint 有安全上限，不会因为一个极大用户计数立即尝试
预留同样数量的记录。

## 10. 方程与传播 API

### 10.1 `EquationScanStatus`

```text
EquationSatisfied
EquationForced
EquationUnresolved
EquationContradiction
```

### 10.2 `EquationScanResult`

字段：

```julia
status::EquationScanStatus
row::Int32
letter::Int
target::Int32
```

只有 `EquationForced` 时后三个字段有赋值意义。

### 10.3 `scan_equation`

```julia
scan_equation(state, start, word, target)::EquationScanResult
```

扫描 `start^word = target`，不修改状态、不创建行。

### 10.4 `PropagationStats`

字段：

```text
passes
equation_scans
forced_assignments
assignment_conflicts
contradictions
relator_contradictions
required_contradictions
```

### 10.5 传播函数

```julia
stats = PropagationStats()
propagate!(state, problem, stats)
propagate_incremental!(state, problem, stats)
```

trail overload：

```julia
propagate!(state, problem, stats, trail)
propagate_incremental!(state, problem, stats, trail)
```

返回 `true` 表示到达一致 fixpoint，`false` 表示发现矛盾。传播只连接已有
行，不创建新陪集。

## 11. 完整表验证与 canonical API

### 11.1 `ValidationReport`

字段：

```julia
valid::Bool
reason::Symbol
row::Int
column::Int
word_index::Int
```

稳定无效 reason：

```text
:dimension_mismatch
:zero_entry
:entry_out_of_range
:non_permutation
:inverse_mismatch
:relator_failure
:disconnected
:required_failure
:impossible_problem
:excluded_fixed_point
:max_index_exceeded
:exact_index_mismatch
:nonstandard_numbering
```

### 11.2 `trace_complete_word`

```julia
trace_complete_word(table, start, word)::Int
```

在完整表上从 `start` 左到右作用。遍历到的表项会先检查范围，再转换为
平台 `Int`。

### 11.3 `validate_complete_table`

```julia
report = validate_complete_table(
    table,
    problem;
    require_standard=false,
)
```

检查维度、完整性、置换、逆一致性、关系、传递性、required、excluded、
指标和可选 rooted-standard numbering。

### 11.4 完整 C2 表例子

```julia
P = PresentationData(1, [[1, 1]], ["a"])
problem = SearchProblem(P, 2; exact_index=2)

table = Int32[
    2 2
    1 1
]

validate_complete_table(table, problem; require_standard=true).valid
trace_complete_word(table, 1, [1, 1]) # 1
```

### 11.5 标准化与序列化

```julia
standardize_from_base(table, base)::Matrix{Coset}
serialize_table_row_major(table)::Vector{Coset}
lexless(left, right)::Bool
```

`serialize_table_row_major` 明确按行序列化；不能用 Julia column-major 的
`vec(table)` 代替。

### 11.6 `CanonicalKey`

```julia
CanonicalKey(nrows, ncols, data)
canonical_conjugacy_key(table)::CanonicalKey
```

字段：

```julia
nrows::Int
ncols::Int
data::Vector{Coset}
```

构造函数复制数据，并检查维度乘法和每个表项的 Coset 范围。key 支持内容
相等、hash 和排序。

## 12. Schreier、短生成元与置换作用 API

### 12.1 指标与环境生成元数

```julia
subgroup_index(class)::Int
number_of_generators(class)::Int
```

Oscar 同名冲突时写：

```julia
ThreadedLowIndex.number_of_generators(class)
```

### 12.2 `CosetTree`

```julia
tree = coset_tree(class.table)
tree.parent
tree.parent_letter

coset_representatives(class)::Vector{Word}
```

`coset_tree` 按固定列顺序建立以第 1 行为根的 BFS 树。

### 12.3 Schreier 与短生成元

```julia
schreier_generators(class)::Vector{Word}
purejulia_shortgens(P, class)::Vector{Word}
```

### 12.4 生成元置换

```julia
permutations = generator_permutation_vectors(class)
```

满足：

```julia
permutations[g][row] == class.table[row, col(g)]
```

### 12.5 独立验证置换作用

```julia
problem = SearchProblem(P, 8; excluded_words=torsion)

verify_generator_permutation_action(permutations, problem)
verify_generator_permutation_action(class, problem)
```

它直接检查置换结构、指标、关系、传递性和约束，不调用 partial-table 搜索。

## 13. Oscar 边界 API

### 13.1 `presentation_data`

```julia
presentation_data(G::Oscar.FPGroup)::PresentationData
```

只使用 Oscar 公开接口提取有限表示。

### 13.2 `word_from_oscar_element`

```julia
word_from_oscar_element(
    G::Oscar.FPGroup,
    element::Oscar.FPGroupElem,
)::Word
```

要求 `Oscar.parent(element) === G`。

### 13.3 `word_to_oscar_element`

```julia
word_to_oscar_element(
    G::Oscar.FPGroup,
    word::AbstractVector{<:Integer},
)::Oscar.FPGroupElem
```

先验证字母范围，空词返回 `one(G)`。

### 13.4 `to_oscar_subgroup`

```julia
to_oscar_subgroup(G, class) -> (K, embedding)
```

不自动求解一般有限表示群词问题来删除可能恰为单位元的冗余生成元。

### 13.5 `shortgens`

```julia
shortgens(K::Oscar.SubFPGroup)
shortgens(G::Oscar.GAPGroup)
shortgens(G::Oscar.FinGenAbGroup)
shortgens(G::Oscar.Group)
```

- `SubFPGroup`：有限表示/Tietze 加 Nielsen 短化；
- `GAPGroup`、`FinGenAbGroup`：Oscar `small_generating_set`；
- 其他 Oscar `Group`：回退到 `gens`。

## 14. checkpoint API

### 14.1 格式与类型

```julia
CHECKPOINT_FORMAT_VERSION
CheckpointMetadata
SearchCheckpoint
```

metadata 字段：

```julia
format_version::Int
seed_target::Int
total_seeds::Int
completed_seeds::Int
```

### 14.2 创建与推进

```julia
create_search_checkpoint(problem; seed_target=32, incremental=true)
create_search_checkpoint(P, max_index; kwargs...)

advance_search_checkpoint!(
    checkpoint;
    max_seeds=nothing,
    backend=:trail,
)
```

`seed_target` 是目标 frontier 大小，不保证恰好产生同样数量的 seed。巨大
frontier 会发出资源警告，capacity hint 本身有安全上限。

### 14.3 读取结果与恢复

```julia
checkpoint_result(checkpoint; verify_results=true)
resume_search(
    checkpoint;
    max_seeds=nothing,
    backend=:trail,
    verify_results=true,
)
```

### 14.4 稳定读写

```julia
write_search_checkpoint(io_or_path, checkpoint)
read_search_checkpoint(io_or_path)::SearchCheckpoint
```

格式 magic 为 `TLIXCP1`，使用固定宽度小端整数、UTF-8 字符串和 row-major
表，不使用 Julia `Serialization`。所有写入的 `UInt8/UInt64/Int64` 字段都会
先检查范围；读取时检查计数乘法、表维度和可用 payload。

## 15. 完整导出 API 索引

### 15.1 词与表示

```text
Letter
Word
inverse_letter
inverse_word
free_reduce
multiply_words
validate_word
word_to_string
PresentationData
SearchProblem
```

### 15.2 主搜索、结果与控制

```text
low_index_table_classes
threaded_low_index_subgroup_classes
LowIndexTableClass
LowIndexSearchResult
LowIndexStats
SearchStatus
SearchLimits
SearchCancellationToken
cancel!
is_cancelled
```

### 15.3 Oscar 边界

```text
presentation_data
word_from_oscar_element
word_to_oscar_element
to_oscar_subgroup
shortgens
```

### 15.4 陪集表与 trail

```text
Coset
SearchState
AssignmentStatus
AssignmentUnchanged
AssignmentApplied
AssignmentConflict
AssignmentIndexLimit
col
invcol
letter_from_col
lookup
assign_existing!
create_and_assign!
copy_state
first_undefined
active_table_view
active_table_copy
UndoRecord
TrailMarker
Trail
mark_trail
rollback!
```

### 15.5 验证与 canonical

```text
ValidationReport
trace_complete_word
validate_complete_table
CanonicalKey
standardize_from_base
serialize_table_row_major
lexless
canonical_conjugacy_key
```

### 15.6 Schreier 与作用

```text
subgroup_index
number_of_generators
CosetTree
coset_tree
coset_representatives
schreier_generators
purejulia_shortgens
generator_permutation_vectors
verify_generator_permutation_action
```

### 15.7 方程与传播

```text
EquationScanStatus
EquationSatisfied
EquationForced
EquationUnresolved
EquationContradiction
EquationScanResult
scan_equation
PropagationStats
propagate!
propagate_incremental!
```

### 15.8 checkpoint

```text
CHECKPOINT_FORMAT_VERSION
CheckpointMetadata
SearchCheckpoint
create_search_checkpoint
advance_search_checkpoint!
checkpoint_result
resume_search
write_search_checkpoint
read_search_checkpoint
```

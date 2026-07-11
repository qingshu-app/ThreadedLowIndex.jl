module BenchmarkSupport

using Statistics: median
using ThreadedLowIndex

export benchmark_integer_argument,
       benchmark_result_signature,
       benchmark_median

function benchmark_integer_argument(position, default, description)
    position > length(ARGS) && return default
    value = tryparse(Int, ARGS[position])
    value === nothing && error("$description must be an integer")
    value >= 1 || error("$description must be positive")
    return value
end

function benchmark_result_signature(result)
    return [
        (
            class.canonical_key,
            Tuple(serialize_table_row_major(class.table)),
        ) for class in result.classes
    ]
end

benchmark_median(values) = median(values)

end

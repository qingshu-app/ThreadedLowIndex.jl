function explicitly_isomorphic_actions(
    left::AbstractMatrix{<:Integer},
    right::AbstractMatrix{<:Integer},
)::Bool
    size(left) == size(right) || return false
    degree, column_count = size(left)
    degree >= 1 || throw(ArgumentError("actions must have positive degree"))
    iseven(column_count) || throw(DimensionMismatch("action columns must be paired"))

    for table in (left, right)
        for entry in table
            1 <= entry <= degree ||
                throw(ArgumentError("action table entry is outside its degree"))
        end
    end

    for bijection in oracle_permutations(degree)
        compatible = true
        for row in 1:degree
            for column in 1:column_count
                if bijection[Int(left[row, column])] !=
                   Int(right[bijection[row], column])
                    compatible = false
                    break
                end
            end
            compatible || break
        end
        compatible && return true
    end
    return false
end

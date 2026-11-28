"""
    create_outlier_cluster(x)

Replaces all occurrences of `0` in the input array `x` with a value one greater than the current maximum of `x`.
If there are no zeros in `x`, the array is returned unchanged.

# Arguments
- `x`: An array of numeric values.

# Returns
- An array where all zeros have been replaced by `maximum(x) + 1`, or the original array if no zeros are present.
"""
function create_outlier_cluster(x)
    if any(==(0), x)
        x = replace(x, 0 => maximum(x) + 1)
    end

    x
end

@testitem "create_outlier_cluster" begin
    using TDAmapper.Refiners

    x = [1, 2, 3]
    @test create_outlier_cluster(x) == x

    x[end] = 0
    @test create_outlier_cluster(x) == [1, 2, 3]

    x = [1, 1, 0]
    @test create_outlier_cluster(x) == [1, 1, 2]

    x = [0, 0, 0]
    @test create_outlier_cluster(x) == [1, 1, 1]
end

"""
    refine_cover(X::MetricSpace, C::Covering, R) -> Vector{Vector{Int}}

Refines a given cover `C` of a metric space `X` using the specified refiner `R`.

# Arguments
- `X::MetricSpace`: The metric space containing the data points
- `C::Covering`: The initial cover, represented as a collection of index sets
- `R`: The refiner or clustering method to apply to each subset

# Returns
- `Vector{Vector{Int}}`: A refined cover as a vector of integer index sets,
  with outliers handled appropriately

# Description
For each subset of indices in the cover, the function applies the refiner to
partition the subset into clusters. The process works as follows:

1. For each cover element `ids` in `C` (processed in parallel via `Threads.@threads`):
   - Extract the subset `X[ids]`
   - Apply the refiner `R(X[ids])` to get cluster assignments
   - Map cluster assignments back to original indices
2. Flatten all per-element cluster vectors into a single vector of index sets

Outliers (points assigned to cluster `0` by some clustering methods) are
reassigned to a separate outlier cluster *inside the refiner* (via
`create_outlier_cluster`) while the data is still cluster labels, before the
labels are mapped back to point indices.

# Examples
```julia
using TDAmapper
using TDAmapper.Refiners

X = EuclideanSpace([[1.0, 2.0], [3.0, 4.0], [2.0, 3.0], [1.5, 2.5]])
C = [[1, 2, 4], [2, 3, 4]]  # Initial covering
R = DBscan(radius=0.5)      # DBSCAN refiner

refined_cover = refine_cover(X, C, R)
# Returns clustered index sets based on the clustering results
```

# See Also
- [`create_outlier_cluster`](@ref): Handles outlier reassignment
- [`AbstractRefiner`](@ref): Interface for refiner implementations
"""
function refine_cover(X::MetricSpace, C::Covering, R)
    # Pre-allocate one slot per cover element; each thread writes to its own slot
    per_element = Vector{Vector{Vector{Int}}}(undef, length(C))

    Threads.@threads for i in eachindex(C)
        ids = C[i]
        if isempty(ids)
            per_element[i] = Vector{Vector{Int}}()
        else
            per_element[i] = _cluster_members(ids, R(X[ids]))
        end
    end

    # Flatten per-element results into a single covering.
    # Outlier (cluster-0) reassignment is performed inside each refiner on the
    # cluster-assignment vector (e.g. `DBscan` calls `create_outlier_cluster`).
    # By the time we have flattened to point-index sets, the label-0 information
    # is gone, so no further outlier handling is needed here.
    return isempty(per_element) ? Vector{Int}[] : reduce(vcat, per_element)
end

_cluster_members(ids, labels) = [ids[findall(==(label), labels)] for label in unique(labels)]

function _cluster_members(ids, labels::Vector{T}) where {T<:Integer}
    isempty(labels) && return Vector{Int}[]
    low, high = extrema(labels)
    slots = 1 <= low && high <= length(labels) ? zeros(Int, Int(high)) : Dict{T,Int}()
    return _cluster_members(ids, labels, slots)
end

function _cluster_members(ids, labels, slots)
    clusters = Vector{Int}[]
    for (i, label) in enumerate(labels)
        slot = get(slots, label, 0)
        if iszero(slot)
            push!(clusters, Int[])
            slot = length(clusters)
            slots[label] = slot
        end
        push!(clusters[slot], ids[i])
    end
    return clusters
end

@testitem "Refinement groups labels in first-occurrence order" begin
    using TDAmapper.Refiners

    ids = [14, 8, 2, 8, 36, 21]
    for labels in ([4, 2, 4, 4, 1, 2], Int32[-7, 30, -7, -7, 0, 30])
        @test Refiners._cluster_members(ids, labels) == [[14, 2, 8], [8, 21], [36]]
    end
    @test isempty(Refiners._cluster_members(Int[], Int[]))
end

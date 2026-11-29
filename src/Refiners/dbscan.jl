import Clustering as CL
using Distances
using NearestNeighbors: KDTree, inrange!

"""
    DBscan{T<:Real, M<:Distances.SemiMetric}

A struct for configuring the DBSCAN clustering algorithm.

# Type Parameters
- `T<:Real`: The numeric type for the radius parameter
- `M<:Distances.SemiMetric`: The concrete metric type

# Fields
- `radius::T=0.1`: The maximum distance between two samples for them to be considered as in the same neighborhood.
- `metric::M`: The distance metric to use (default is `Euclidean()`).
- `min_neighbors::Int=1`: The minimum number of neighbors required for a point to be considered a core point.
- `min_cluster_size::Int=1`: The minimum number of points required to form a cluster.
"""
@kwdef struct DBscan{T<:Real, M<:Distances.SemiMetric} <: AbstractRefiner
    radius::T = 0.1
    metric::M = Euclidean()
    min_neighbors::Int = 1
    min_cluster_size::Int = 1
end

"""
    (cl::DBscan)(X::MetricSpace)

Apply the DBSCAN clustering algorithm to a `MetricSpace` object `X` using the parameters specified in the `DBscan` struct.

# Arguments
- `X::MetricSpace`: The input data as a `MetricSpace` object.

# Returns
- Cluster assignments as an array, with outliers assigned to a separate cluster.
"""
function _reference_dbscan(cl, X)
    return CL.dbscan(
        as_matrix(X), cl.radius
        ; metric=cl.metric, min_neighbors=cl.min_neighbors,
        min_cluster_size=cl.min_cluster_size
    ).assignments
end

(cl::DBscan)(X::MetricSpace) = create_outlier_cluster(_reference_dbscan(cl, X))

function (cl::DBscan{<:Real,Euclidean})(X::EuclideanSpace{D,T}) where {D,T<:Union{Float32,Float64}}
    if length(X) >= 64 && 0 < cl.radius && isfinite(cl.radius) &&
       cl.min_neighbors >= 1 && cl.min_cluster_size >= 1 && all(p -> all(isfinite, p), X)
        return create_outlier_cluster(_streaming_dbscan(cl, X))
    end
    return create_outlier_cluster(_reference_dbscan(cl, X))
end

_dbscan_normal_radius_squared(radius, T) = 0.0

function _dbscan_normal_radius_squared(radius::Union{Float32,Float64}, T)
    squared = abs2(radius)
    # Work with squared distances away from underflow and overflow.
    return floatmin(T) <= squared <= floatmax(T) / 8 ? squared : zero(squared)
end

function _isolated_dbscan_group!(expanded, tree, points, seed, neighbors, radius, diameter_limit)
    length(neighbors) >= 8 || return false
    low = high = points[seed]
    @inbounds for point in neighbors
        coord = points[point]
        low = min.(low, coord)
        high = max.(high, coord)
    end
    sum(abs2, high - low) < diameter_limit || return false
    # The bounding box certifies a clique. Any vertex connected to it is
    # within twice the radius of the seed, with room for rounding.
    empty!(expanded)
    inrange!(expanded, tree, points[seed], 2radius)
    return length(expanded) == length(neighbors)
end

function _streaming_dbscan(cl, points::EuclideanSpace{1,T}) where {T}
    squared = _dbscan_normal_radius_squared(cl.radius, T)
    if cl.min_neighbors == 1 && cl.min_cluster_size == 1 && !iszero(squared)
        return _dbscan_line_components(points, squared)
    end
    return _streaming_tree_dbscan(cl, points)
end

include("grid_dbscan.jl")

function _streaming_dbscan(cl, points::EuclideanSpace{2,Float64})
    if cl.radius isa Float64 && cl.min_neighbors == 1 && cl.min_cluster_size == 1 &&
       1024 <= length(points) < typemax(Int32) &&
       !iszero(_dbscan_normal_radius_squared(cl.radius, Float64))
        labels = _dbscan_grid_components(points, cl.radius)
        labels === nothing || return labels
    end
    return _streaming_tree_dbscan(cl, points)
end

_streaming_dbscan(cl, points) = _streaming_tree_dbscan(cl, points)

function _dbscan_line_components(points, radius_squared)
    coordinates = first.(points)
    order = sortperm(coordinates)
    labels = Vector{Int}(undef, length(points))
    group = 0
    last = first(order)
    @inbounds for point in order
        if iszero(group) || abs2(coordinates[point] - coordinates[last]) > radius_squared
            group += 1
        end
        labels[point] = group
        last = point
    end
    # The public labels rank components by their first input point.
    ranks = zeros(Int, group)
    next = 0
    @inbounds for point in eachindex(labels)
        group = labels[point]
        if iszero(ranks[group])
            next += 1
            ranks[group] = next
        end
        labels[point] = ranks[group]
    end
    return labels
end

function _streaming_tree_dbscan(cl, points::EuclideanSpace{D,T}) where {D,T}
    tree = KDTree(points, cl.metric)
    n = length(points)
    seen = falses(n)
    stamp = zeros(Int, n)
    labels = zeros(Int, n)
    queue, neighbors, members, expanded = Int[], Int[], Int[], Int[]
    radius = cl.radius
    check_cliques = D <= 3 && !iszero(_dbscan_normal_radius_squared(radius, T))
    diameter_limit = check_cliques ? (0.9radius)^2 : 0.0
    group = 0

    @inbounds for seed in eachindex(points)
        seen[seed] && continue
        seen[seed] = true
        empty!(neighbors)
        inrange!(neighbors, tree, points[seed], radius)
        length(neighbors) >= cl.min_neighbors || continue

        if !iszero(diameter_limit) &&
           _isolated_dbscan_group!(expanded, tree, points, seed, neighbors, radius, diameter_limit)
            if length(neighbors) >= cl.min_cluster_size
                group += 1
                for point in neighbors
                    labels[point] = group
                end
            end
            for point in neighbors
                seen[point] = true
            end
            continue
        end

        empty!(queue)
        empty!(members)
        push!(queue, seed)
        head = 1
        while head <= length(queue)
            if head != 1
                empty!(neighbors)
                inrange!(neighbors, tree, points[queue[head]], cl.radius)
            end
            core = length(neighbors) >= cl.min_neighbors
            for point in neighbors
                if stamp[point] != seed
                    stamp[point] = seed
                    push!(members, point)
                end
                if core && !seen[point]
                    # The first time a point enters the queue determines its visit order.
                    seen[point] = true
                    push!(queue, point)
                end
            end
            head += 1
        end

        if length(members) >= cl.min_cluster_size
            group += 1
            for point in members
                labels[point] = group
            end
        end
    end
    return labels
end

function TDAmapper.validate(r::DBscan)
    r.radius > 0 || throw(MapperArgumentError("DBscan — radius must be > 0, got $(r.radius)"))
    r.min_neighbors >= 1 || throw(MapperArgumentError("DBscan — min_neighbors must be >= 1, got $(r.min_neighbors)"))
    r.min_cluster_size >= 1 || throw(MapperArgumentError("DBscan — min_cluster_size must be >= 1, got $(r.min_cluster_size)"))
    return nothing
end

@testitem "validate DBscan" begin
    using TDAmapper
    using TDAmapper.Refiners
    @test_throws MapperArgumentError validate(DBscan(radius=-1.0))
    @test_throws MapperArgumentError validate(DBscan(radius=0.0))
    @test_throws MapperArgumentError validate(DBscan(min_neighbors=0))
    @test_throws MapperArgumentError validate(DBscan(min_cluster_size=0))
    @test isnothing(validate(DBscan(radius=0.5, min_neighbors=2, min_cluster_size=1)))
end

@testitem "DBscan preserves border and discarded-group labels" begin
    using TDAmapper.Refiners

    # Two compact neighborhoods share a bridge, with a sparse border and
    # a separate clique. The wider query detects the shared neighborhood.
    for T in (Float32, Float64)
        coordinates = repeat([T[0, 0], T[1/16, 0], T[5/32, 0],
                              T[1, 1], T[33/32, 1]], inner=15)
        append!(coordinates, [T[7/32, 0], T[11/32, 0]])
        points = EuclideanSpace(coordinates)
        for n in (1, 8, 20, 36), size in (1, 15, 36)
            refiner = DBscan(radius=T(1/8), min_neighbors=n, min_cluster_size=size)
            expected = Refiners._reference_dbscan(refiner, points)
            @test Refiners._streaming_dbscan(refiner, points) == expected
            @test refiner(points) == Refiners.create_outlier_cluster(expected)
        end
    end
end

@testitem "Line DBscan preserves closed gaps and input label order" begin
    using TDAmapper.Refiners

    for T in (Float32, Float64)
        values = repeat(T[3, -2, 3.125, -1.875, 1, 0, 0.125], 13)
        points = EuclideanSpace([[value] for value in values])
        refiner = DBscan(radius=T(0.125))
        @test refiner(points) == Refiners._reference_dbscan(refiner, points)
        @test refiner(points)[1:7] == [1, 2, 1, 2, 3, 4, 4]
    end
end

@testitem "Grid DBscan preserves components and threshold fallback" begin
    using Random, TDAmapper.Refiners

    rng = MersenneTwister(8431)
    coords = rand(rng, 2, 1300)
    coords[:, 1300] = coords[:, 1]
    for radius in (0.05, 0.1, 0.2, 2.0)
        points = EuclideanSpace(coords)
        refiner = DBscan(; radius)
        @test Refiners._dbscan_grid_components(points, radius) ==
              Refiners._streaming_tree_dbscan(refiner, points)
        @test refiner(points) == Refiners._reference_dbscan(refiner, points)
    end

    points = EuclideanSpace(repeat([[0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                                   [0.0, 1.0]], inner=256))
    radius = 0.5
    @test isnothing(Refiners._dbscan_grid_components(points, radius))
    refiner = DBscan(; radius)
    @test refiner(points) == Refiners._reference_dbscan(refiner, points)

    # Adjacent grid cells can be dense even when no edge connects them.
    points = EuclideanSpace(repeat([[0.0, 0.0], [0.65, 0.15]], inner=512))
    @test isnothing(Refiners._dbscan_grid_components(points, radius))
    @test refiner(points) == vcat(fill(1, 512), fill(2, 512))
end

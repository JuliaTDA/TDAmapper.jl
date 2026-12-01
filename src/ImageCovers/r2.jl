using ..IntervalCovers: Uniform, ManualCover, LogarithmicCover, QuantileCover,
    _uniform_intervals, _logarithmic_intervals, _quantile_intervals

"""
    R2Cover{C1<:AbstractIntervalCover, C2<:AbstractIntervalCover} <: AbstractImageCover

A 2D pullback cover for filter functions f: X → ℝ².

Constructs a grid covering by taking the Cartesian product of two interval covers.
Each grid cell is the intersection of one interval from cover1 and one from cover2.

# Fields
- `f_X::Vector{Tuple{Float64,Float64}}`: Filter values as (f₁, f₂) pairs
- `cover1::C1`: Interval cover along the first filter axis
- `cover2::C2`: Interval cover along the second filter axis

# Examples
```julia
using TDAmapper
using MetricSpaces.Datasets: sphere
using TDAmapper.ImageCovers, TDAmapper.IntervalCovers

X = sphere(100, dim=3)
f = [(p[1], p[2]) for p in X]  # Use first two coordinates as filters
C = R2Cover(f, Uniform(length=5, expansion=0.3), Uniform(length=5, expansion=0.3))
cover = make_cover(C)  # Returns vector of index vectors
```
"""
@kwdef struct R2Cover{C1<:AbstractIntervalCover, C2<:AbstractIntervalCover} <: AbstractImageCover
    f_X::Vector{Tuple{Float64,Float64}}
    cover1::C1
    cover2::C2
end

# Constructor that accepts any 2-tuple element type
function R2Cover(f_X::Vector{<:Tuple{<:Real,<:Real}}, c1::AbstractIntervalCover, c2::AbstractIntervalCover)
    f_converted = [(Float64(a), Float64(b)) for (a, b) in f_X]
    R2Cover(f_X=f_converted, cover1=c1, cover2=c2)
end

"""
    TDAmapper.make_cover(c::R2Cover) -> Vector{Vector{Int}}

Generate the 2D pullback covering from an R2Cover.

For each pair of intervals (I1, I2) from the Cartesian product of the two interval
covers, finds all indices i such that f_X[i][1] ∈ I1 and f_X[i][2] ∈ I2.
Empty cells are omitted.
"""
function TDAmapper.make_cover(c::R2Cover)
    f1 = [t[1] for t in c.f_X]
    f2 = [t[2] for t in c.f_X]
    return _pullback_grid(c.f_X, c.cover1(f1), c.cover2(f2))
end

const _AxisFitCover = Union{Uniform,ManualCover,LogarithmicCover,QuantileCover}

function TDAmapper.make_cover(c::R2Cover{<:_AxisFitCover,<:_AxisFitCover})
    rows = _fit_grid_axis(c.cover1, c.f_X, Val(1))
    cols = _fit_grid_axis(c.cover2, c.f_X, Val(2))
    return _pullback_grid(c.f_X, rows, cols)
end

_fit_grid_axis(c::ManualCover, points, axis) = c.intervals

function _fit_grid_axis(c::Uniform, points, ::Val{A}) where {A}
    return _uniform_intervals(() -> extrema(point -> point[A], points), c.length, c.expansion)
end

function _fit_grid_axis(c::LogarithmicCover, points, ::Val{A}) where {A}
    return _logarithmic_intervals(() -> extrema(point -> point[A], points), c.n_intervals, c.expansion)
end

function _fit_grid_axis(c::QuantileCover, points, ::Val{A}) where {A}
    # The projected vector belongs to this fit and can be sorted in place.
    return _quantile_intervals(() -> sort!([point[A] for point in points]), c.n_intervals, c.expansion)
end

function _pullback_grid(values, intervals1, intervals2)
    cover = Vector{Vector{Int}}()
    for I1 in intervals1
        for I2 in intervals2
            cell = [i for i in eachindex(values) if values[i][1] ∈ I1 && values[i][2] ∈ I2]
            isempty(cell) || push!(cover, cell)
        end
    end
    return cover
end

function _pullback_grid(values, intervals1::Vector{<:Interval}, intervals2::Vector{<:Interval})
    nrows, ncols = length(intervals1), length(intervals2)
    (isempty(values) || iszero(nrows) || iszero(ncols)) && return empty_cover(0)
    rows, cols = _interval_index(intervals1), _interval_index(intervals2)
    # Use dense storage when the number of possible cells is modest.
    if nrows <= max(64, length(values) ÷ 4) ÷ ncols
        if length(values) >= 131_072 && !(rows isa Vector || cols isa Vector)
            rows = _grid_interval_bins(rows, values, Val(1))
            cols = _grid_interval_bins(cols, values, Val(2))
            # Four byte-sized endpoints per point use at most 1 MiB.
            if length(values) <= 262_144 && max(nrows, ncols) <= typemax(UInt8)
                return _pullback_grid_cached(values, rows, cols, nrows, ncols)
            end
            return _pullback_grid_exact(values, rows, cols, nrows, ncols)
        end
        cover = Vector{Vector{Int}}(undef, nrows * ncols)
        _fill_pullback_grid!(cover, values, rows, cols, ncols)
        return _compact_grid_cover!(cover)
    end
    cells = Dict{Tuple{Int,Int},Vector{Int}}()
    _fill_pullback_grid!(cells, values, rows, cols, ncols)
    return [cells[cell] for cell in sort!(collect(keys(cells)))]
end

struct _GridIntervalBins{I}
    exact::I
    origin::Float64
    scale::Float64
    last_bin::Float64
    ranges::Vector{UInt16}
end

@inline function _grid_bin(value, origin, scale, last_bin)
    return unsafe_trunc(Int, clamp((value - origin) * scale, 0.0, last_bin)) + 1
end

_grid_interval_bins(index::_OrderedIntervals) = _grid_interval_bins(index, index.intervals)
_grid_interval_bins(index::_HintedIntervals) = _grid_interval_bins(index, index.binary.intervals)
_grid_interval_bins(index, _) = index

function _grid_interval_bins(index, intervals::Vector{<:Interval{<:Union{Float32,Float64}}})
    length(intervals) <= typemax(UInt8) || return index
    origin = Float64(first(intervals).a)
    upper = Float64(last(intervals).b)
    if !isfinite(upper - origin)
        # The outer bins can handle unbounded tails through the exact search.
        origin = Float64(first(intervals).b)
        upper = Float64(last(intervals).a)
    end
    bin_count = min(4_096, 128 * length(intervals))
    step = (upper - origin) / bin_count
    scale = inv(step)
    0.0 < step < Inf && 0.0 < scale < Inf || return index
    last_bin = Float64(bin_count - 1)
    # Each entry stores two one-based endpoints. Zero requests an exact search.
    ranges = zeros(UInt16, bin_count)
    @inbounds for bin in eachindex(ranges)
        value = origin + (bin - 0.5) * step
        if isfinite(value) && _grid_bin(value, origin, scale, last_bin) == bin
            matches = _matching_intervals(index, value)
            ranges[bin] = isempty(matches) ? 0x0100 : (UInt16(first(matches)) << 8) | UInt16(last(matches))
        end
    end
    # The bin mapping is monotone. Membership is constant within a bin unless it contains an endpoint.
    @inbounds for interval in intervals
        ranges[_grid_bin(Float64(interval.a), origin, scale, last_bin)] = 0
        ranges[_grid_bin(Float64(interval.b), origin, scale, last_bin)] = 0
    end
    return _GridIntervalBins(index, origin, scale, last_bin, ranges)
end

function _grid_interval_bins(index, values, ::Val{A}) where {A}
    bins = _grid_interval_bins(index)
    bins isa _GridIntervalBins || return bins
    # Skip the table when the lens often lands on bins that still need a search.
    budget = 32
    @inbounds for i in 1:cld(length(values), 128):length(values)
        value = values[i][A]
        if !isnan(value) && iszero(_grid_bin_range(bins, value))
            budget -= 1
            iszero(budget) && return index
        end
    end
    return bins
end

@inline function _grid_bin_range(index::_GridIntervalBins, value)
    bin = _grid_bin(value, index.origin, index.scale, index.last_bin)
    return @inbounds index.ranges[bin]
end

@inline function _matching_intervals(index::_GridIntervalBins, value::Float64)
    isnan(value) && return 1:0
    code = _grid_bin_range(index, value)
    iszero(code) && return _matching_intervals(index.exact, value)
    return Int(code >> 8):Int(code & 0x00ff)
end

function _pullback_grid_exact(values, rows, cols, nrows, ncols)
    slots = zeros(Int, nrows * ncols)
    _fill_pullback_grid_exact!(nothing, slots, values, rows, cols, ncols)
    cover = _allocate_grid_members(slots)
    fill!(slots, 0)
    _fill_pullback_grid_exact!(cover, slots, values, rows, cols, ncols)
    return _compact_grid_cover!(cover)
end

function _allocate_grid_members(slots)
    cover = Vector{Vector{Int}}(undef, length(slots))
    @inbounds for cell in eachindex(slots)
        n = slots[cell]
        iszero(n) || (cover[cell] = Vector{Int}(undef, n))
    end
    return cover
end

function _compact_grid_cover!(cover)
    first_empty = findfirst(cell -> !isassigned(cover, cell), eachindex(cover))
    isnothing(first_empty) && return cover
    next = first_empty
    @inbounds for cell in (first_empty + 1):length(cover)
        if isassigned(cover, cell)
            cover[next] = cover[cell]
            next += 1
        end
    end
    return resize!(cover, next - 1)
end

function _fill_pullback_grid_exact!(cover, slots, values, rows, cols, ncols)
    @inbounds for (i, (x, y)) in enumerate(values)
        matching_rows = _matching_intervals(rows, x)
        isempty(matching_rows) && continue
        matching_cols = _matching_intervals(cols, y)
        for row in matching_rows, col in matching_cols
            cell = (row - 1) * ncols + col
            slots[cell] += 1
            isnothing(cover) || (cover[cell][slots[cell]] = i)
        end
    end
    return nothing
end

function _pullback_grid_cached(values, rows, cols, nrows, ncols)
    slots = zeros(Int, nrows * ncols)
    ranges = Vector{NTuple{4,UInt8}}(undef, length(values))
    @inbounds for (i, (x, y)) in enumerate(values)
        matching_rows = _matching_intervals(rows, x)
        matching_cols = _matching_intervals(cols, y)
        if isempty(matching_rows) || isempty(matching_cols)
            ranges[i] = (0x01, 0x00, 0x01, 0x00)
            continue
        end
        ranges[i] = (first(matching_rows), last(matching_rows),
                     first(matching_cols), last(matching_cols))
        for row in matching_rows, col in matching_cols
            slots[(row - 1) * ncols + col] += 1
        end
    end
    cover = _allocate_grid_members(slots)
    fill!(slots, 0)
    @inbounds for (i, (first_row, last_row, first_col, last_col)) in enumerate(ranges)
        for row in Int(first_row):Int(last_row), col in Int(first_col):Int(last_col)
            cell = (row - 1) * ncols + col
            slots[cell] += 1
            cover[cell][slots[cell]] = i
        end
    end
    return _compact_grid_cover!(cover)
end

function _interval_matches!(matches, intervals::Vector, value)
    empty!(matches)
    for (j, interval) in enumerate(intervals)
        value ∈ interval && push!(matches, j)
    end
    return matches
end

_interval_matches!(matches, index::Union{_OrderedIntervals,_HintedIntervals}, value) = _matching_intervals(index, value)

@inline function _grid_members(cells::Vector, row, col, ncols)
    cell = (row - 1) * ncols + col
    if !isassigned(cells, cell)
        @inbounds cells[cell] = Int[]
    end
    return @inbounds cells[cell]
end

@inline _grid_members(cells::Dict, row, col, ncols) = get!(Vector{Int}, cells, (row, col))

function _fill_pullback_grid!(cells, values, rows, cols, ncols)
    row_matches, col_matches = Int[], Int[]
    for (i, (x, y)) in enumerate(values)
        matching_rows = _interval_matches!(row_matches, rows, x)
        isempty(matching_rows) && continue
        matching_cols = _interval_matches!(col_matches, cols, y)
        for row in matching_rows, col in matching_cols
            push!(_grid_members(cells, row, col, ncols), i)
        end
    end
    return cells
end

function TDAmapper.validate(c::R2Cover)
    isempty(c.f_X) && throw(MapperArgumentError("R2Cover — f_X must not be empty"))
    return nothing
end

@testitem "R2Cover" begin
    using TDAmapper
    using TDAmapper.ImageCovers, TDAmapper.IntervalCovers

    # Simple 2D grid test
    f = [(0.0, 0.0), (1.0, 0.0), (0.0, 1.0), (1.0, 1.0)]
    C = R2Cover(f, Uniform(length=2, expansion=0.1), Uniform(length=2, expansion=0.1))
    cover = make_cover(C)
    @test !isempty(cover)
    @test all(v -> !isempty(v), cover)
    # Each point should appear in at least one cell
    all_indices = vcat(cover...)
    @test all(i -> i ∈ all_indices, 1:4)
end

@testitem "Grid pullback preserves ordering and overlapping memberships" begin
    using TDAmapper.ImageCovers, TDAmapper.IntervalCovers

    values = [(0.0, 0.0), (1.0, 0.0), (0.5, 1.0), (0.0, 0.0), (Inf, NaN), (-0.0, -0.0)]
    for count in (3, 12)
        for second in ([Interval(i, i + 1.0) for i in 0.0:(count - 1)],
                       [Interval(0.0, count - i) for i in 0.0:(count - 1)])
            first = [Interval(i / 2, (i + 2) / 2) for i in 0:(count - 1)]
            expected = [[i for (i, (x, y)) in enumerate(values) if x ∈ row && y ∈ col]
                        for row in first for col in second]
            @test make_cover(R2Cover(values, ManualCover(first), ManualCover(second))) == filter!(!isempty, expected)
        end
    end
end

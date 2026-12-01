using ..TDAmapper: Interval

"""
    R1Cover{T<:Real, I<:Interval} <: AbstractImageCover

A covering implementation for real-valued filter functions on metric spaces.

# Type Parameters
- `T<:Real`: The numeric type for filter values
- `I<:Interval`: The concrete interval type

# Fields
- `f_X::Vector{T}`: The filter values computed on the metric space
- `U::Vector{I}`: The interval covering of the filter's range

# Description
`R1Cover` implements image coverings for filter functions f: X → ℝ by:
1. Taking the filter values f_X = [f(x₁), f(x₂), ..., f(xₙ)]
2. Using an interval covering U of the range of f
3. Computing the pullback covering by finding points whose filter values fall in each interval

This is the standard approach used in classical mapper algorithms.

# Constructors
- `R1Cover(f_X, U)`: Direct construction with filter values and intervals
- `R1Cover(f_X, int_cov::AbstractIntervalCover)`: Construction using an interval covering strategy

# Examples
```julia
using TDAmapper
using TDAmapper.ImageCovers, TDAmapper.IntervalCovers

# Method 1: Direct construction
f_X = [1.0, 2.5, 3.2, 1.8]
U = [Interval(1.0, 2.0), Interval(1.5, 3.0), Interval(2.5, 3.5)]
cover = R1Cover(f_X=f_X, U=U)

# Method 2: Using an interval covering
uniform_cover = Uniform(expansion=0.2)
cover2 = R1Cover(f_X, uniform_cover)

# Generate the actual covering
covering = make_cover(cover)  # Returns vector of index vectors
```

# See Also
- [`make_cover`](@ref): Generate the covering from this strategy
- [`TDAmapper.IntervalCovers.AbstractIntervalCover`](@ref): Interface for interval covering strategies
- [`TDAmapper.IntervalCovers.Uniform`](@ref): A common interval covering implementation
"""
@kwdef struct R1Cover{T<:Real, I<:Interval} <: AbstractImageCover
    f_X::Vector{T}
    U::Vector{I}
end

"""
    R1Cover(f_X, int_cov::AbstractIntervalCover) -> R1Cover

Construct an R1Cover using an interval covering strategy.

# Arguments
- `f_X`: Vector of filter values
- `int_cov::AbstractIntervalCover`: Strategy for covering the filter's range

# Returns
- `R1Cover`: Configured with the filter values and computed intervals

# Description
This constructor applies the interval covering strategy to the range of the filter
values to automatically generate the interval covering.
"""
function R1Cover(f_X, int_cov::AbstractIntervalCover)
    R1Cover(f_X=f_X, U=int_cov(f_X))
end

"""
    TDAmapper.make_cover(img_cov::R1Cover) -> Vector{Vector{Int}}

Generate the pullback covering from an R1Cover.

# Arguments
- `img_cov::R1Cover`: The image cover configuration

# Returns
- `Vector{Vector{Int}}`: A covering where each element is a vector of indices 
  of points whose filter values fall within the corresponding interval

# Description
For each interval in `img_cov.U`, this function finds all indices i such that 
`img_cov.f_X[i] ∈ interval`, creating the pullback covering f⁻¹(U).

# Examples
```julia
f_X = [1.0, 2.0, 3.0]
U = [Interval(0.5, 1.5), Interval(1.5, 2.5), Interval(2.5, 3.5)]
img_cov = R1Cover(f_X=f_X, U=U)
covering = make_cover(img_cov)  # Returns [[1], [2], [3]]
```
"""
# extend method from main module
function TDAmapper.make_cover(img_cov::R1Cover)
    return _pullback_line(img_cov.f_X, _interval_index(img_cov.U), length(img_cov.U))
end

struct _OrderedIntervals{I<:Interval}
    intervals::Vector{I}
end

function _interval_index(intervals::Vector{<:Interval})
    length(intervals) >= 8 || return intervals
    @inbounds for i in 2:length(intervals)
        previous, current = intervals[i - 1], intervals[i]
        previous.a <= current.a && previous.b <= current.b || return intervals
    end
    return _hint_interval_index(_OrderedIntervals(intervals))
end

struct _HintedIntervals{I}
    binary::I
    lower_origin::Float64
    lower_inverse::Float64
    upper_origin::Float64
    upper_inverse::Float64
end

_hint_interval_index(index) = index

function _hint_interval_index(index::_OrderedIntervals{<:Interval{<:Union{Float32,Float64}}})
    intervals = index.intervals
    n = length(intervals)
    a, b = Float64(intervals[1].a), Float64(intervals[1].b)
    lower = (n - 1) / (Float64(last(intervals).a) - a)
    upper = (n - 1) / (Float64(last(intervals).b) - b)
    all(x -> isfinite(x) && x > 0, (lower, upper)) || return index
    @inbounds for (i, interval) in enumerate(intervals)
        abs((Float64(interval.a) - a) * lower - (i - 1)) <= 0.5 || return index
        abs((Float64(interval.b) - b) * upper - (i - 1)) <= 0.5 || return index
    end
    return _HintedIntervals(index, a, lower, b, upper)
end

@inline function _interval_cut(before, lo, hi)
    while lo < hi
        mid = lo + (hi - lo) ÷ 2
        if before(mid)
            lo = mid + 1
        else
            hi = mid
        end
    end
    return lo
end

@inline function _hinted_cut(before, value, origin, inverse, count)
    coordinate = clamp((Float64(value) - origin) * inverse, 0.0, Float64(count - 1))
    guess = unsafe_trunc(Int, coordinate) + 1
    # Check the exact closed endpoints before accepting the approximation.
    if before(guess)
        next = guess + 1
        (next > count || !before(next)) && return next
        return _interval_cut(before, next + 1, count + 1)
    end
    (guess == 1 || before(guess - 1)) && return guess
    return _interval_cut(before, 1, guess - 1)
end

@inline function _matching_intervals(index::_HintedIntervals, value::Union{Float32,Float64})
    isnan(value) && return 1:0
    intervals = index.binary.intervals
    count = length(intervals)
    first = _hinted_cut(i -> (@inbounds intervals[i].b) < value,
                        value, index.upper_origin, index.upper_inverse, count)
    last = _hinted_cut(i -> (@inbounds intervals[i].a) <= value,
                       value, index.lower_origin, index.lower_inverse, count) - 1
    return first:last
end

@inline _matching_intervals(index::_HintedIntervals, value) = _matching_intervals(index.binary, value)

@inline function _matching_intervals(index::_OrderedIntervals, value)
    intervals = index.intervals
    stop = length(intervals) + 1
    # Search both closed endpoints, with ordinary comparisons for signed zeros.
    first = _interval_cut(i -> !(value <= (@inbounds intervals[i].b)), 1, stop)
    last = _interval_cut(i -> (@inbounds intervals[i].a) <= value, first, stop) - 1
    return first:last
end

function _pullback_line(values, intervals::Vector, count)
    cover = empty_cover(count)
    isempty(cover) && return cover
    @inbounds for (i, value) in enumerate(values), (j, interval) in enumerate(intervals)
        value ∈ interval && push!(cover[j], i)
    end
    return cover
end

function _pullback_line(values, index::Union{_OrderedIntervals,_HintedIntervals}, count)
    # A second scan pays off once the member vectors are large.
    if length(values) ÷ count >= 8_192
        return _pullback_line_exact(values, index, count)
    end
    cover = empty_cover(count)
    @inbounds for (i, value) in enumerate(values), j in _matching_intervals(index, value)
        push!(cover[j], i)
    end
    return cover
end

function _pullback_line_exact(values, index, count)
    slots = zeros(Int, count)
    @inbounds for value in values, j in _matching_intervals(index, value)
        slots[j] += 1
    end
    cover = [Vector{Int}(undef, n) for n in slots]
    fill!(slots, 0)
    @inbounds for (i, value) in enumerate(values), j in _matching_intervals(index, value)
        slots[j] += 1
        cover[j][slots[j]] = i
    end
    return cover
end

function TDAmapper.validate(c::R1Cover)
    isempty(c.f_X) && throw(MapperArgumentError("R1Cover — f_X must not be empty"))
    isempty(c.U) && throw(MapperArgumentError("R1Cover — U must not be empty (no intervals)"))
    return nothing
end

@testitem "validate R1Cover" begin
    using TDAmapper
    using TDAmapper.ImageCovers

    X = float([1, 2, 3])
    U = [Interval(0.0, 1.5), Interval(1.0, 3.5)]

    @test_throws MapperArgumentError validate(R1Cover(f_X=Float64[], U=U))
    @test_throws MapperArgumentError validate(R1Cover(f_X=X, U=Interval{Float64}[]))
    @test isnothing(validate(R1Cover(f_X=X, U=U)))
end

@testitem "R1Cover" begin
    using TDAmapper
    using TDAmapper.ImageCovers

    f_X = float([1, 2, 3])
    U = [Interval(0.0, 0.5), Interval(0.5, 1.5), Interval(1.5, 4.0)]
    img_cov = R1Cover(f_X=f_X, U=U)
    cover = make_cover(img_cov)

    @test cover == [[], [1], [2, 3]]


    f_X = Float64[]
    U = [Interval(0.0, 1.0), Interval(1.0, 2.0)]
    img_cov = R1Cover(f_X=f_X, U=U)
    cover = make_cover(img_cov)    
   
    @test cover == [[], []]


    f_X = float([1, 2, 3])
    U = Interval[]
    img_cov = R1Cover(f_X=f_X, U=U)
    cover = make_cover(img_cov)
   
    @test cover == []
end

@testitem "Ordered pullback includes exact interval endpoints" begin
    using TDAmapper.ImageCovers

    intervals = [Interval(-Inf, -1.0), Interval(-2.0, -0.0), Interval(-1.0, 0.0),
                 Interval(0.0, 0.0), Interval(0.0, 0.0), Interval(0.0, 0.5),
                 Interval(0.5, 1.0), Interval(1.0, Inf)]
    values = [0.0, -Inf, Inf, -0.0, 0.5, prevfloat(0.5), nextfloat(0.5), -1.0, NaN]
    expected = [findall(x -> x ∈ interval, values) for interval in intervals]
    @test make_cover(R1Cover(values, intervals)) == expected
    @test make_cover(R1Cover(values, reverse(intervals))) == reverse(expected)
end

@testitem "Hinted interval lookup verifies exact boundaries" begin
    using TDAmapper.ImageCovers

    for T in (Float32, Float64)
        intervals = [Interval(T(i) - T(0.75), T(i) + T(0.75)) for i in 1:32]
        @test ImageCovers._interval_index(intervals) isa ImageCovers._HintedIntervals
        values = T[-Inf, Inf, NaN]
        for interval in intervals, bound in (interval.a, interval.b)
            append!(values, (prevfloat(bound), bound, nextfloat(bound)))
        end
        reference = [findall(x -> x ∈ interval, values) for interval in intervals]
        @test make_cover(R1Cover(values, intervals)) == reference
    end
end

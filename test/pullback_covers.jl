using TDAmapper, TDAmapper.ImageCovers, TDAmapper.IntervalCovers

@testset "Exactly sized pullback covers" begin
    values = repeat([-Inf, -1.0, -0.0, 0.0, prevfloat(0.5), 0.5, Inf, NaN], 16_384)
    regular = [Interval(x, x + 0.5) for x in -3.5:0.5:4.0]
    irregular = [Interval(-Inf, -3.0); regular[2:14]; Interval(3.5, Inf)]
    for intervals in (regular, irregular, reverse(regular))
        expected = [findall(value -> value in interval, values) for interval in intervals]
        @test make_cover(R1Cover(f_X=values, U=intervals)) == expected
    end

    points = collect(zip(values, reverse(values)))
    for (rows, cols) in ((regular, regular), (regular, irregular), (regular, reverse(regular)))
        expected = [[i for (i, (x, y)) in enumerate(points) if x in row && y in col]
            for row in rows for col in cols]
        spec = R2Cover(points, ManualCover(rows), ManualCover(cols))
        @test make_cover(spec) == filter!(!isempty, expected)
    end
    @test isempty(make_cover(R2Cover(fill((10.0, 10.0), length(points)),
        ManualCover(regular), ManualCover(regular))))
end

@testset "Grid pullbacks omit unoccupied cells in cell order" begin
    axes = ManualCover([Interval(x, x + 0.5) for x in 0.0:15.0])
    pattern = [(3.25, 1.25), (-1.0, -1.0), (3.25, 1.25), (0.25, 14.5),
               (8.0, 7.0), (NaN, 4.0), (15.5, 15.5)]
    for copies in (256, 18_725, 37_450)
        points = repeat(pattern, copies)
        expected = [[i for i in eachindex(points) if mod1(i, length(pattern)) in offsets]
                    for offsets in ((4,), (1, 3), (5,), (7,))]
        cover = make_cover(R2Cover(points, axes, axes))
        @test cover == expected
        push!(cover[1], 0)
        @test cover[2:end] == expected[2:end]
    end
end

@testset "Grid interval lookup preserves closed endpoints" begin
    regular = [Interval(x, x + 1.0) for x in -3.5:0.5:4.0]
    irregular = [Interval(exp2(x), exp2(x) * 1.5) for x in -8:6]
    singletons = [Interval(x, x) for x in Float32.(-127:127)]
    extended = [Interval(-Inf, first(regular).b); regular[2:end-1]; Interval(last(regular).a, Inf)]
    for intervals in (regular, irregular, singletons, extended)
        exact = ImageCovers._interval_index(intervals)
        bins = ImageCovers._grid_interval_bins(exact)
        @test bins isa ImageCovers._GridIntervalBins
        values = [-Inf, Inf, NaN, -0.0, 0.0]
        for interval in intervals, endpoint in Float64.((interval.a, interval.b))
            append!(values, (prevfloat(endpoint), endpoint, nextfloat(endpoint)))
        end
        @test all(value -> ImageCovers._matching_intervals(bins, value) ==
                          findall(interval -> value in interval, intervals), values)
    end

    for intervals in (fill(Interval(-Inf, Inf), 8), fill(Interval(0.0, 0.0), 8),
                      [Interval(x, x + 1.0) for x in 1.0:256.0])
        exact = ImageCovers._interval_index(intervals)
        @test ImageCovers._grid_interval_bins(exact) === exact
    end

    exact = ImageCovers._interval_index(regular)
    points = fill((0.0, 0.125), 256)
    @test ImageCovers._grid_interval_bins(exact, points, Val(1)) === exact
    @test ImageCovers._grid_interval_bins(exact, points, Val(2)) isa ImageCovers._GridIntervalBins
end

@testset "Axis fitting preserves 2D cover members" begin
    points = [(-0.0, 3.0), (0.0, -0.0), (4.0, 0.0), (1.0, 1.0),
              (2.0, 4.0), (1.0, 1.0), (prevfloat(1.0), nextfloat(2.0))]
    snapshot = copy(points)
    covers = (Uniform(length=3, expansion=0.25), LogarithmicCover(n_intervals=4),
              QuantileCover(n_intervals=4), ManualCover([0.0, 0.5, 4.0]))
    x, y = first.(points), last.(points)
    for cover1 in covers, cover2 in covers
        rows, cols = cover1(x), cover2(y)
        expected = [[i for (i, (u, v)) in enumerate(points) if u in row && v in col]
                    for row in rows for col in cols]
        @test make_cover(R2Cover(points, cover1, cover2)) == filter!(!isempty, expected)
    end
    @test isequal(points, snapshot)
    @test isequal(x, first.(snapshot))
    @test isequal(y, last.(snapshot))
end

struct _SnapshotCover{F} <: AbstractIntervalCover
    seen::Vector{Vector{Float64}}
    on_fit::F
end

function (cover::_SnapshotCover)(values::Vector{Float64})
    push!(cover.seen, copy(values))
    cover.on_fit()
    return [Interval(-Inf, Inf)]
end

@testset "Custom 2D covers receive independent projections" begin
    points = [(1.0, 2.0), (3.0, 4.0)]
    seen = Vector{Float64}[]
    first = _SnapshotCover(seen, () -> (points[1] = (5.0, 6.0)))
    second = _SnapshotCover(seen, () -> nothing)
    @test make_cover(R2Cover(f_X=points, cover1=first, cover2=second)) == [[1, 2]]
    @test seen == [[1.0, 3.0], [2.0, 4.0]]
end

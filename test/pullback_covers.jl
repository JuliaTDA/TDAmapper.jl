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

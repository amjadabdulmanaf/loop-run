from app.geo import haversine_m, overlap_ratio, path_length_m


def test_haversine_one_degree_lat():
    assert abs(haversine_m(0, 0, 1, 0) - 111_195) < 50


def test_path_length():
    pts = [[0, 0], [0.001, 0], [0.002, 0]]
    assert abs(path_length_m(pts) - 222.4) < 1


def test_overlap_zero_for_square_loop():
    pts = [[0, 0], [0, 0.001], [0.001, 0.001], [0.001, 0], [0, 0]]
    assert overlap_ratio(pts) == 0


def test_overlap_full_for_out_and_back():
    pts = [[0, 0], [0.001, 0], [0.002, 0], [0.001, 0], [0, 0]]
    assert overlap_ratio(pts) == 1.0


def test_overlap_partial():
    # square loop with a 1-segment spur run out and back
    pts = [[0, 0], [0, 0.001], [0.001, 0.001], [0.001, 0.002], [0.001, 0.001], [0.001, 0], [0, 0]]
    r = overlap_ratio(pts)
    assert 0.3 < r < 0.4


def test_simplify_removes_collinear_points_and_keeps_ends():
    from app.geo import simplify
    pts = [[0, i * 0.00001] for i in range(100)]  # straight line, ~1 m spacing
    out = simplify(pts, 3.0)
    assert out == [pts[0], pts[-1]]


def test_simplify_keeps_corners():
    from app.geo import simplify
    pts = [[0, 0], [0, 0.0005], [0, 0.001], [0.0005, 0.001], [0.001, 0.001]]
    out = simplify(pts, 3.0)
    assert [0, 0.001] in out and len(out) == 3

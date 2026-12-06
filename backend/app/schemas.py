from typing import Literal

from pydantic import BaseModel, Field

Mode = Literal["run", "walk"]


class LoopRequest(BaseModel):
    lat: float = Field(..., ge=-90, le=90)
    lon: float = Field(..., ge=-180, le=180)
    distance_m: int = Field(..., ge=500, le=42_000, description="Target loop length in metres")
    mode: Mode = "run"
    count: int = Field(3, ge=1, le=5, description="How many loop options to return")
    variant: int = Field(0, ge=0, description="Change this to 'shuffle' and get different loops")


class LoopOption(BaseModel):
    id: str
    seed: int
    distance_m: float
    target_m: int
    ascent_m: float
    descent_m: float
    est_duration_s: int
    overlap_ratio: float = Field(..., description="Share of the loop run twice (out-and-back bits)")
    score: float = Field(..., description="Lower is better")
    points: list[list[float]] = Field(..., description="[[lat, lon], ...] starting and ending at start")


class LoopResponse(BaseModel):
    start: list[float]
    target_m: int
    mode: Mode
    variant: int
    options: list[LoopOption]


class GeocodeResult(BaseModel):
    label: str
    lat: float
    lon: float

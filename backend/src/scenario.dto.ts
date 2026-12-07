import { IsNumber, Max, Min } from 'class-validator';

export class ScenarioDto {
  @IsNumber({}, { message: 'latitude numérique requise' })
  @Min(-90)
  @Max(90)
  lat: number;

  @IsNumber({}, { message: 'longitude numérique requise' })
  @Min(-180)
  @Max(180)
  lon: number;

  @IsNumber({}, { message: 'magnitude numérique requise' })
  @Min(3)
  @Max(9)
  magnitude: number;
}

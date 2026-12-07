import { Controller,Get,Headers,MessageEvent,Param,ParseIntPipe,Post,Query,Sse,UnauthorizedException,BadRequestException,ServiceUnavailableException,Body,Res } from '@nestjs/common';
import type { Response } from 'express';
import { Observable,interval,map,merge,finalize } from 'rxjs';
import { Throttle } from '@nestjs/throttler';
import { AppService } from './app.service';
import { ScenarioDto } from './scenario.dto';

@Controller('api')
export class AppController {
  private sseConnections=0;
  constructor(private readonly appService:AppService) {}

  @Get('health') health(){return this.appService.health();}
  @Get('hopitaux') getHopitaux(){return this.appService.getHopitaux();}
  @Get('secteurs') getSecteurs(){return this.appService.getSecteurs();}
  @Get('failles') getFailles(){return this.appService.getFailles();}
  @Get('voronoi') getVoronoi(){return this.appService.getVoronoi();}
  @Get('clusters') getClusters(){return this.appService.getClusters();}
  @Get('stats') getStats(){return this.appService.getStats();}

  @Get('tiles/:z/:x/:y.png')
  async getTile(@Param('z') z:string,@Param('x') x:string,@Param('y') y:string,@Res() res:Response){
    const tile=await this.appService.getTile(z,x,y);
    res.setHeader('Content-Type',tile.contentType);
    res.setHeader('Cache-Control','public, max-age=86400');
    res.status(tile.status).send(tile.buffer);
  }

  @Get('alertes') getAlertes(@Query('limit') limit?:string){
    const parsed=Number(limit??10); if(!Number.isInteger(parsed)||parsed<1||parsed>50) throw new BadRequestException('limit doit être un entier entre 1 et 50');
    return this.appService.getAlertes(parsed);
  }
  @Get('alertes/:id') getAlerte(@Param('id',ParseIntPipe) id:number){return this.appService.getAlertes(1,id);}
  @Get('dispatch') getDispatch(@Query('lat') lat:string,@Query('lon') lon:string){
    const latitude=Number(lat),longitude=Number(lon); if(!Number.isFinite(latitude)||!Number.isFinite(longitude)) throw new BadRequestException('lat et lon numériques requis');
    if(latitude<-90||latitude>90||longitude<-180||longitude>180) throw new BadRequestException('coordonnées hors limites');
    return this.appService.getNearestHopitaux(latitude,longitude);
  }

  @Post('scenario')
  @Throttle({default:{limit:5,ttl:60000}})
  createScenario(@Body() body:ScenarioDto,@Headers('x-api-key') apiKey?:string){
    const required=process.env.SCENARIO_API_KEY;if(required&&apiKey!==required) throw new UnauthorizedException('Clé API invalide');
    return this.appService.createScenario(body.lat,body.lon,body.magnitude);
  }

  @Post('reservations/reset') resetReservations(){return this.appService.resetReservations();}

  @Sse('stream')
  @Throttle({default:{limit:30,ttl:60000}})
  stream():Observable<MessageEvent>{
    const maximum=Number(process.env.SSE_MAX_CONNECTIONS||100);if(this.sseConnections>=maximum) throw new ServiceUnavailableException('Plafond SSE atteint');
    this.sseConnections++;
    const alertes=this.appService.nouvellesAlertes$.pipe(map(id=>({data:{id}} as MessageEvent)));
    const ping=interval(20000).pipe(map(()=>({data:{ping:true}} as MessageEvent)));
    return merge(alertes,ping).pipe(finalize(()=>{this.sseConnections--;}));
  }
}

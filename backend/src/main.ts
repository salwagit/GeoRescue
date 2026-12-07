import 'reflect-metadata';
import { NestFactory } from '@nestjs/core';
import { NestExpressApplication } from '@nestjs/platform-express';
import { ValidationPipe } from '@nestjs/common';
import { join } from 'path';
import helmet from 'helmet';
import { json } from 'express';

async function bootstrap() {
  const { AppModule } = await import('./app.module');
  const app = await NestFactory.create<NestExpressApplication>(AppModule);
  app.use(helmet({contentSecurityPolicy:false}));
  app.use(json({limit:'32kb'}));
  app.useStaticAssets(join(process.cwd(), 'public'));
  app.useGlobalPipes(new ValidationPipe({whitelist:true,transform:true,forbidNonWhitelisted:true}));
  const origin = process.env.CORS_ORIGIN;
  app.enableCors(origin ? {origin:origin.split(',').map(v=>v.trim())} : undefined);
  await app.listen(3000,'0.0.0.0');
  console.log('GeoRescue API disponible sur http://localhost:3000');
}
bootstrap();

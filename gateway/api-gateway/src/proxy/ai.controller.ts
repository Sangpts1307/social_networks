import { Body, Controller, Delete, Get, HttpException, Param, Patch, Post, Put, Query, Req, Res, UseGuards } from '@nestjs/common';
import type { Request, Response } from 'express';
import { IdentitySessionGuard, type GatewayIdentityUser } from './identity-session.guard';
import { AiClient } from './ai-client';
type AuthRequest = Request & { identityUser?: GatewayIdentityUser };

@Controller('v1')
@UseGuards(IdentitySessionGuard)
export class AiController {
  constructor(private readonly client: AiClient) {}
  @Get('ai/status')
  extended0(@Param() params: Record<string, string>, @Query() query: Record<string, unknown>, @Body() body: unknown, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward(`/ai/status`, 'GET', query, body, req, res);
  }
  @Post('ai/suggestions')
  extended1(@Param() params: Record<string, string>, @Query() query: Record<string, unknown>, @Body() body: unknown, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward(`/ai/suggestions`, 'POST', query, body, req, res);
  }
  @Get('ai/search')
  extended2(@Param() params: Record<string, string>, @Query() query: Record<string, unknown>, @Body() body: unknown, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward(`/ai/search`, 'GET', query, body, req, res);
  }
  @Post('ai/curation/concepts')
  proposeConcept(@Query() query: Record<string, unknown>, @Body() body: unknown, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward('/ai/curation/concepts', 'POST', query, body, req, res);
  }
  @Get('ai/curation/concepts')
  concepts(@Query() query: Record<string, unknown>, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward('/ai/curation/concepts', 'GET', query, undefined, req, res);
  }
  @Get('ai/curation/concepts/approved')
  approvedConcepts(@Query() query: Record<string, unknown>, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward('/ai/curation/concepts/approved', 'GET', query, undefined, req, res);
  }
  @Get('ai/curation/pending')
  pendingConcepts(@Req() req: AuthRequest, @Res() res: Response) {
    return this.forward('/ai/curation/pending', 'GET', {}, undefined, req, res);
  }
  @Get('ai/curation/graph/approved')
  approvedGraph(@Req() req: AuthRequest, @Res() res: Response) {
    return this.forward('/ai/curation/graph/approved', 'GET', {}, undefined, req, res);
  }
  @Get('ai/curation/sources/:sourceType/:sourceId/graph')
  sourceGraph(@Param('sourceType') sourceType: string, @Param('sourceId') sourceId: string,
    @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward(`/ai/curation/sources/${encodeURIComponent(sourceType)}/${encodeURIComponent(sourceId)}/graph`,
      'GET', {}, undefined, req, res);
  }
  @Get('ai/curation/sources/:sourceType/:sourceId/related')
  relatedSources(@Param('sourceType') sourceType: string, @Param('sourceId') sourceId: string,
    @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward(`/ai/curation/sources/${encodeURIComponent(sourceType)}/${encodeURIComponent(sourceId)}/related`,
      'GET', {}, undefined, req, res);
  }
  @Post('ai/curation/concepts/:conceptId/review')
  reviewConcept(@Param('conceptId') id: string, @Body() body: unknown, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward(`/ai/curation/concepts/${encodeURIComponent(id)}/review`, 'POST', {}, body, req, res);
  }
  @Post('ai/curation/concepts/:conceptId/sync')
  syncConcept(@Param('conceptId') id: string, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward(`/ai/curation/concepts/${encodeURIComponent(id)}/sync`, 'POST', {}, {}, req, res);
  }
  @Patch('ai/curation/concepts/:conceptId')
  editConcept(@Param('conceptId') id: string, @Body() body: unknown, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward(`/ai/curation/concepts/${encodeURIComponent(id)}`, 'PATCH', {}, body, req, res);
  }
  @Post('ai/curation/concepts/:conceptId/revoke')
  revokeConcept(@Param('conceptId') id: string, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward(`/ai/curation/concepts/${encodeURIComponent(id)}/revoke`, 'POST', {}, {}, req, res);
  }
  @Post('ai/curation/concepts/:conceptId/merge')
  mergeConcept(@Param('conceptId') id: string, @Body() body: unknown, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward(`/ai/curation/concepts/${encodeURIComponent(id)}/merge`, 'POST', {}, body, req, res);
  }
  @Post('ai/curation/relations')
  proposeRelation(@Body() body: unknown, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward('/ai/curation/relations', 'POST', {}, body, req, res);
  }
  @Get('ai/curation/relations')
  relations(@Query() query: Record<string, unknown>, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward('/ai/curation/relations', 'GET', query, undefined, req, res);
  }
  @Get('ai/curation/relations/pending')
  pendingRelations(@Req() req: AuthRequest, @Res() res: Response) {
    return this.forward('/ai/curation/relations/pending', 'GET', {}, undefined, req, res);
  }
  @Post('ai/curation/relations/:relationId/review')
  reviewRelation(@Param('relationId') id: string, @Body() body: unknown, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward(`/ai/curation/relations/${encodeURIComponent(id)}/review`, 'POST', {}, body, req, res);
  }
  @Post('ai/curation/relations/:relationId/sync')
  syncRelation(@Param('relationId') id: string, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward(`/ai/curation/relations/${encodeURIComponent(id)}/sync`, 'POST', {}, {}, req, res);
  }
  @Patch('ai/curation/relations/:relationId')
  editRelation(@Param('relationId') id: string, @Body() body: unknown, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward(`/ai/curation/relations/${encodeURIComponent(id)}`, 'PATCH', {}, body, req, res);
  }
  @Post('ai/curation/relations/:relationId/revoke')
  revokeRelation(@Param('relationId') id: string, @Req() req: AuthRequest, @Res() res: Response) {
    return this.forward(`/ai/curation/relations/${encodeURIComponent(id)}/revoke`, 'POST', {}, {}, req, res);
  }
  private async forward(path: string, method: 'GET' | 'POST' | 'PATCH' | 'PUT' | 'DELETE', query: Record<string, unknown>, body: unknown, req: AuthRequest, res: Response) {
    const user = req.identityUser;
    if (!user) throw new HttpException({ message: 'Unauthenticated.' }, 401);
    if (user.must_change_password) throw new HttpException({ message: 'Password change required.', code: 'PASSWORD_CHANGE_REQUIRED' }, 403);
    const search = new URLSearchParams();
    for (const [key, value] of Object.entries(query)) {
      if (typeof value !== 'string') throw new HttpException({ message: 'Query parameters must be strings.' }, 422);
      search.set(key, value);
    }
    path += search.size ? `?${search}` : '';
    const result = await this.client.request(method, path, user, method === 'GET' || method === 'DELETE' ? undefined : body, req.header('x-request-id'), req.header('idempotency-key'));
    res.setHeader('Cache-Control', 'no-store');
    return result.status === 204 ? res.status(204).end() : res.status(result.status).json(result.data);
  }
}

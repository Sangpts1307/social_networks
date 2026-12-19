<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;

class KnowledgeIngestionController extends Controller
{
    public function publishEvents(Request $request)
    {
        $this->authenticate($request);
        $count = app(\App\Services\OutboxPublisher::class)->publish(100);
        return response()->json(['data' => ['published' => $count]]);
    }

    private function authenticate(Request $request): void
    {
        $key = (string) config('services.gateway_key');
        abort_unless(strlen($key) >= 32 && hash_equals($key, (string) $request->header('x-learning-gateway-key')), 401);
    }

    public function changes(Request $request)
    {
        $this->authenticate($request);
        $after = $request->query('after', '1970-01-01 00:00:00');
        $afterId = $request->query('after_id', '00000000-0000-0000-0000-000000000000');
        abort_unless(is_string($after) && preg_match('/^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$/', $after) && is_string($afterId) && preg_match('/^[0-9a-f-]{36}$/i', $afterId), 422);
        $rows = DB::table('documents')->where(function ($q) use ($after, $afterId) {
                $q->where('updated_at', '>', $after)->orWhere(function ($q) use ($after, $afterId) {
                    $q->where('updated_at', '=', $after)->where('id', '>', $afterId);
                });
            })->orderBy('updated_at')->orderBy('id')->limit(501)
            ->get(['id', 'organization_id', 'updated_at']);
        return response()->json(['data' => $rows->take(500)->values(), 'meta' => ['has_more' => $rows->count() > 500]]);
    }

    public function source(Request $request, string $organizationId, string $documentId)
    {
        $this->authenticate($request);
        $document = DB::table('documents')->where('organization_id', $organizationId)->where('id', $documentId)
            ->first(['id', 'organization_id', 'title', 'summary', 'topic_id', 'category_id', 'org_unit_id', 'owner_user_id',
                'published_version_id', 'updated_at', 'document_status', 'confidentiality', 'published_at', 'archived_at', 'deleted_at']);
        if (! $document || $document->document_status !== 'published' || $document->confidentiality !== 'internal'
            || ! $document->published_at || $document->archived_at || $document->deleted_at) {
            return response()->json(['data' => ['active' => false]]);
        }
        $file = DB::table('document_files')->where('document_version_id', $document->published_version_id)
            ->where('scan_status', 'clean')->orderBy('uploaded_at')->first();
        if (! $file) return response()->json(['data' => ['active' => false]]);
        abort_if($file->size_bytes > 10 * 1024 * 1024, 413, 'File is too large to index.');
        $bytes = Storage::disk(config('documents.disk'))->get($file->object_key);
        abort_unless(strlen($bytes) <= 10 * 1024 * 1024, 413);
        return response()->json(['data' => [
            'active' => true, 'source_type' => 'document', 'source_id' => $document->id,
            'organization_id' => $document->organization_id, 'title' => $document->title,
            'summary' => $document->summary, 'topic_id' => $document->topic_id,
            'category_id' => $document->category_id, 'org_unit_id' => $document->org_unit_id,
            'owner_user_id' => $document->owner_user_id, 'version_id' => $document->published_version_id, 'updated_at' => $document->updated_at,
            'file_id' => $file->id, 'filename' => $file->original_filename,
            'mime_type' => $file->mime_type, 'sha256' => hash('sha256', $bytes),
            'file_base64' => base64_encode($bytes),
        ]]);
    }
}

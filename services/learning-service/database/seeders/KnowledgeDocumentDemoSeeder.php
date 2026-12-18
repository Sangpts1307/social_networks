<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Ramsey\Uuid\Uuid;

class KnowledgeDocumentDemoSeeder extends Seeder
{
    public function run(): void
    {
        $root = env('LEARNING_DEMO_DOCUMENT_ROOT', dirname(base_path(), 3).'/knowledge_learning');
        $catalog = json_decode(file_get_contents($root.'/catalog.json'), true, flags: JSON_THROW_ON_ERROR);
        $records = collect($catalog['documents'])->keyBy('document_code');
        $organizationId = '10000000-0000-4000-8000-000000000001';
        $userId = '30000000-0000-4000-8000-000000000002';
        foreach ($records->keys() as $index => $code) {
            $item = $records->get($code);
            if (! $item) throw new \RuntimeException("Missing catalog entry: {$code}");
            $source = realpath($root.'/'.$item['relative_path']);
            if (! $source || ! str_starts_with($source, realpath($root).DIRECTORY_SEPARATOR)) throw new \RuntimeException("Missing source file: {$code}");
            $topicCode = 'kb-'.strtolower(explode('-', $code)[1]);
            $topicId = DB::table('knowledge_topics')->where('organization_id', $organizationId)->where('code', $topicCode)->value('id');
            if (! $topicId) {
                $topicId = (string) Str::uuid();
                DB::table('knowledge_topics')->insert(['id' => $topicId, 'organization_id' => $organizationId, 'code' => $topicCode, 'name' => $item['department'], 'description' => 'Tài liệu từ kho tri thức ĐATN', 'status' => 'active', 'sort_order' => $index + 1, 'created_at' => now(), 'updated_at' => now()]);
            }
            $number = $index + 1;
            // Stable IDs make repeat imports safe even when the catalog is reordered.
            $documentId = Uuid::uuid5(Uuid::NAMESPACE_DNS, 'openhello.document.'.$code)->toString();
            $versionId = Uuid::uuid5(Uuid::NAMESPACE_DNS, 'openhello.document.version.'.$code.'.'.$item['version'])->toString();
            $existing = DB::table('documents')->where('organization_id', $organizationId)->where('title', $code.' · '.$item['title'])->first();
            if ($existing) {
                $documentId = $existing->id;
                $versionId = $existing->current_version_id;
            }
            $filename = basename($source);
            $key = "organizations/{$organizationId}/documents/{$documentId}/versions/{$versionId}/original.docx";
            if (! Storage::disk(config('documents.disk'))->exists($key) && ! Storage::disk(config('documents.disk'))->put($key, file_get_contents($source))) throw new \RuntimeException("Cannot store {$code}");
            if (! DB::table('documents')->where('id', $documentId)->exists()) {
                DB::table('documents')->insert(['id' => $documentId, 'organization_id' => $organizationId, 'topic_id' => $topicId, 'category_id' => null, 'org_unit_id' => null, 'owner_user_id' => $userId, 'title' => $code.' · '.$item['title'], 'summary' => $item['title'].' — '.$item['department'], 'document_status' => 'draft', 'confidentiality' => 'internal', 'current_version_id' => $versionId, 'published_version_id' => null, 'published_at' => null, 'created_at' => now(), 'updated_at' => now()]);
                DB::table('document_versions')->insert(['id' => $versionId, 'document_id' => $documentId, 'version_number' => 1, 'version_label' => $item['version'], 'created_by_user_id' => $userId, 'approval_status' => 'draft', 'approved_by_user_id' => null, 'approved_at' => null, 'created_at' => now(), 'updated_at' => now()]);
            }
            if (! DB::table('document_files')->where('document_version_id', $versionId)->exists()) {
                DB::table('document_files')->insert(['id' => (string) Str::uuid(), 'document_version_id' => $versionId, 'object_key' => $key, 'original_filename' => $filename, 'mime_type' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document', 'size_bytes' => filesize($source), 'sha256' => hash_file('sha256', $source), 'scan_status' => 'pending', 'extraction_status' => 'pending', 'preview_status' => 'pending', 'uploaded_at' => now(), 'created_at' => now(), 'updated_at' => now()]);
            }
            // Earlier imports marked their files clean without a scanner. Correct only
            // those known draft records; never rewrite a reviewed or published file.
            if ($existing && $existing->document_status === 'draft' && DB::table('document_versions')->where('id', $versionId)->where('approval_status', 'approved')->exists()) {
                DB::table('document_versions')->where('id', $versionId)->update(['approval_status' => 'draft', 'approved_by_user_id' => null, 'approved_at' => null]);
                DB::table('document_files')->where('document_version_id', $versionId)->update(['scan_status' => 'pending']);
            }
        }
    }
}

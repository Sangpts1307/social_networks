<?php

namespace Tests\Feature;

use App\Auth\RemoteIdentityUser;
use App\Filament\Pages\KnowledgeDocuments;
use App\Services\IdentityGatewayClient;
use App\Services\LearningGatewayClient;
use Illuminate\Support\Facades\Http;
use Livewire\Livewire;
use Mockery;
use Tests\TestCase;

class KnowledgeDocumentsPageTest extends TestCase
{
    public function test_knowledge_documents_table_layout_filters_and_bulk_delete(): void
    {
        $learning = Mockery::mock(LearningGatewayClient::class);
        $identity = Mockery::mock(IdentityGatewayClient::class);
        $this->app->instance(LearningGatewayClient::class, $learning);
        $this->app->instance(IdentityGatewayClient::class, $identity);

        $doc1 = [
            'id' => '11111111-1111-4111-8111-111111111111',
            'title' => 'KB-HR-008 · Hướng dẫn thử việc',
            'summary' => 'Tóm tắt mờ không nên hiển thị',
            'topic_id' => 'topic-hr',
            'topic_name' => 'Nhân sự',
            'category_id' => 'cat-onboard',
            'category_name' => 'Hội nhập',
            'org_unit_id' => 'unit-hr',
            'document_status' => 'published',
            'current_version_number' => 1,
            'current_version_approval_status' => 'approved',
            'current_file_id' => 'file-1',
            'current_filename' => 'kb-hr-008.pdf',
            'current_file_mime_type' => 'application/pdf',
            'current_file_scan_status' => 'clean',
        ];

        $doc2 = [
            'id' => '22222222-2222-4222-8222-222222222222',
            'title' => 'KB-IT-001 · Quy trình bảo mật',
            'summary' => 'Tóm tắt bảo mật',
            'topic_id' => 'topic-it',
            'topic_name' => 'Công nghệ thông tin',
            'category_id' => null,
            'category_name' => null,
            'org_unit_id' => null,
            'document_status' => 'draft',
            'current_version_number' => 1,
            'current_version_approval_status' => 'draft',
            'current_file_id' => 'file-2',
            'current_filename' => 'kb-it-001.docx',
            'current_file_mime_type' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
            'current_file_scan_status' => 'clean',
        ];

        $allDocs = [$doc1, $doc2];

        $learning->shouldReceive('get')
            ->with('documents', 'test-token')
            ->andReturn(['data' => $allDocs]);

        $learning->shouldReceive('get')
            ->with('taxonomy', 'test-token')
            ->andReturn(['data' => [
                'topics' => [
                    ['id' => 'topic-hr', 'code' => 'hr', 'name' => 'Nhân sự'],
                    ['id' => 'topic-it', 'code' => 'it', 'name' => 'Công nghệ thông tin'],
                ],
                'categories' => [
                    ['id' => 'cat-onboard', 'topic_id' => 'topic-hr', 'code' => 'onboard', 'name' => 'Hội nhập'],
                ],
            ]]);

        $identity->shouldReceive('get')
            ->with('org-units', 'test-token')
            ->andReturn(['data' => [
                ['id' => 'unit-hr', 'name' => 'Phòng Nhân sự'],
                ['id' => 'unit-it', 'name' => 'Phòng CNTT'],
            ]]);

        $learning->shouldReceive('send')
            ->once()
            ->with('POST', "documents/{$doc1['id']}/lifecycle", 'test-token', ['action' => 'delete'])
            ->andReturn(['data' => ['ok' => true]]);

        $learning->shouldReceive('send')
            ->once()
            ->with('POST', "documents/{$doc2['id']}/lifecycle", 'test-token', ['action' => 'delete'])
            ->andReturn(['data' => ['ok' => true]]);

        $this->actingAs($this->adminUser(), 'admin');
        session(['admin.identity_token' => 'test-token']);

        $component = Livewire::test(KnowledgeDocuments::class)
            ->assertSee('KB-HR-008 · Hướng dẫn thử việc')
            ->assertDontSee('Tóm tắt mờ không nên hiển thị')
            ->assertDontSee('Phiên bản')
            ->assertSee('Quyền truy cập')
            ->assertSee('Xuất bản')
            ->assertSee('Lưu trữ')
            ->assertSeeHtml('aria-label="Chọn tất cả trên trang"')
            ->assertSeeHtml('aria-label="Xem tài liệu"')
            ->assertSeeHtml('aria-label="Tải xuống"')
            ->assertSeeHtml('aria-label="Xóa"');

        // Filter by department
        $component->set('orgUnitFilter', 'unit-hr')
            ->assertSee('KB-HR-008 · Hướng dẫn thử việc')
            ->assertDontSee('KB-IT-001 · Quy trình bảo mật');

        // Filter by internal (no department)
        $component->set('orgUnitFilter', 'internal')
            ->assertSee('KB-IT-001 · Quy trình bảo mật')
            ->assertDontSee('KB-HR-008 · Hướng dẫn thử việc');

        // Filter by topic & file type
        $component->call('resetFilters')
            ->set('topicFilter', 'topic-hr')
            ->set('fileFilter', 'pdf')
            ->assertSee('KB-HR-008 · Hướng dẫn thử việc')
            ->assertDontSee('KB-IT-001 · Quy trình bảo mật');

        // Select all on page & bulk delete
        $component->call('resetFilters')
            ->call('toggleSelectPage')
            ->assertSet('selectedIds', [$doc1['id'], $doc2['id']])
            ->call('deleteSelected')
            ->assertSet('selectedIds', []);
    }

    public function test_docx_preview_renders_tables_headings_lists_and_escapes_html(): void
    {
        $docId = '03b76a95-b446-5adc-9abc-353e97e87f44';
        $learning = Mockery::mock(LearningGatewayClient::class);
        $this->app->instance(LearningGatewayClient::class, $learning);

        $learning->shouldReceive('get')
            ->once()
            ->with("documents/{$docId}/file-url?disposition=inline", 'test-token')
            ->andReturn(['data' => [
                'url' => 'http://minio.local/test.docx',
                'mime_type' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
            ]]);

        $xml = '<?xml version="1.0" encoding="UTF-8"?>
            <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
              <w:body>
                <w:p><w:pPr><w:pStyle w:val="Title"/></w:pPr><w:r><w:t>Hướng dẫn an toàn</w:t></w:r></w:p>
                <w:tbl>
                  <w:tr><w:tc><w:p><w:r><w:t>Thuộc tính</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Giá trị</w:t></w:r></w:p></w:tc></w:tr>
                  <w:tr><w:tc><w:p><w:r><w:rPr><w:b/></w:rPr><w:t>Đơn vị</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Phòng HSE &lt;script&gt;</w:t></w:r></w:p></w:tc></w:tr>
                </w:tbl>
                <w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>Mục đích</w:t></w:r></w:p>
                <w:p><w:pPr><w:pStyle w:val="ListBullet"/></w:pPr><w:r><w:t>Kiểm tra dây an toàn</w:t></w:r></w:p>
              </w:body>
            </w:document>';

        $tmp = tempnam(sys_get_temp_dir(), 'docx-test-');
        $zip = new \ZipArchive();
        $zip->open($tmp, \ZipArchive::CREATE | \ZipArchive::OVERWRITE);
        $zip->addFromString('word/document.xml', $xml);
        $zip->close();
        $docxBytes = file_get_contents($tmp);
        @unlink($tmp);

        Http::fake([
            'http://minio.local/test.docx' => Http::response($docxBytes, 200),
        ]);

        $response = $this->actingAs($this->adminUser(), 'admin')
            ->withSession(['admin.identity_token' => 'test-token'])
            ->get(route('admin.knowledge-documents.preview', ['documentId' => $docId, 'name' => 'KB-HSE-005']));

        $response->assertOk()
            ->assertSee('<div class="doc-title">Hướng dẫn an toàn</div>', false)
            ->assertSee('<th>Thuộc tính</th>', false)
            ->assertSee('<strong>Đơn vị</strong>', false)
            ->assertSee('Phòng HSE &lt;script&gt;', false)
            ->assertDontSee('<script>', false)
            ->assertSee('<h2>Mục đích</h2>', false)
            ->assertSee('<ul>', false)
            ->assertSee('<li>Kiểm tra dây an toàn</li>', false);
    }

    private function adminUser(): RemoteIdentityUser
    {
        return new RemoteIdentityUser([
            'id' => 'admin-1',
            'email' => 'admin@example.com',
            'display_name' => 'Admin User',
            'permissions' => [
                'learning.documents.read',
                'learning.documents.create',
                'learning.documents.upload',
                'learning.documents.review',
                'learning.documents.publish',
                'learning.documents.archive',
                'learning.documents.access.manage',
                'learning.taxonomy.manage',
            ],
        ]);
    }
}

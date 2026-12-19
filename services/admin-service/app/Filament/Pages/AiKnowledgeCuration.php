<?php

namespace App\Filament\Pages;

use App\Auth\RemoteIdentityUser;
use App\Services\AiGatewayClient;
use Filament\Facades\Filament;
use Filament\Notifications\Notification;
use Filament\Support\Icons\Heroicon;

class AiKnowledgeCuration extends ModulePlaceholder
{
    protected string $view = 'filament.pages.ai-knowledge-curation';
    protected static string|\BackedEnum|null $navigationIcon = Heroicon::OutlinedSparkles;
    protected static ?string $navigationLabel = 'Curation tri thức AI';
    protected static \UnitEnum|string|null $navigationGroup = 'AI & tri thức';
    protected static ?int $navigationSort = 40;
    protected static string $moduleDescription = 'Duyệt concept và quan hệ AI đề xuất theo nguồn, phiên bản và chứng cứ.';
    protected static string $moduleOwner = 'ai-knowledge-service';
    protected static array $moduleCapabilities = ['Hàng đợi đề xuất', 'Duyệt/từ chối', 'Đồng bộ Neo4j'];

    public array $concepts = [];
    public array $relations = [];
    public array $approved = [];
    public string $conceptSearch = '';
    public ?string $mergeSourceId = null;
    public ?string $mergeTargetId = null;

    public static function canAccess(): bool
    {
        $user = Filament::auth()->user();
        return $user instanceof RemoteIdentityUser && $user->can('ai.curation.review');
    }

    public function mount(): void
    {
        $this->refreshQueue();
    }

    public function refreshQueue(): void
    {
        $client = app(AiGatewayClient::class);
        $token = (string) session('admin.identity_token');
        $this->concepts = $client->send('GET', 'curation/pending', $token)['data'] ?? [];
        $this->relations = $client->send('GET', 'curation/relations/pending', $token)['data'] ?? [];
        $this->searchApproved();
    }

    public function searchApproved(): void
    {
        abort_unless(static::canAccess(), 403);
        $this->approved = app(AiGatewayClient::class)->send('GET',
            'curation/concepts/approved?q='.rawurlencode($this->conceptSearch),
            (string) session('admin.identity_token'))['data'] ?? [];
    }

    public function mergeConcepts(): void
    {
        abort_unless(static::canAccess(), 403);
        if (! $this->mergeSourceId || ! $this->mergeTargetId || $this->mergeSourceId === $this->mergeTargetId) {
            Notification::make()->title('Chọn hai concept khác nhau.')->danger()->send();
            return;
        }
        $result = app(AiGatewayClient::class)->send('POST',
            'curation/concepts/'.$this->mergeSourceId.'/merge',
            (string) session('admin.identity_token'), ['target_id' => $this->mergeTargetId]);
        Notification::make()->title($result ? 'Đã gộp concept trong graph.' : 'Gộp concept thất bại; kiểm tra quyền và phiên bản nguồn.')
            ->{$result ? 'success' : 'danger'}()->send();
        if ($result) {
            $this->mergeSourceId = $this->mergeTargetId = null;
            $this->searchApproved();
        }
    }

    public function decide(string $type, string $id, string $decision): void
    {
        abort_unless(in_array($type, ['concepts', 'relations'], true) && in_array($decision, ['approve', 'reject'], true)
            && preg_match('/^[0-9a-f-]{36}$/i', $id), 422);
        abort_unless(static::canAccess(), 403);
        $client = app(AiGatewayClient::class);
        $token = (string) session('admin.identity_token');
        $result = $client->send('POST', "curation/{$type}/{$id}/review", $token, ['decision' => $decision]);
        if (! $result) {
            Notification::make()->title('Không thể duyệt. Kiểm tra nguồn và trạng thái concept liên quan.')->danger()->send();
            return;
        }
        if ($decision === 'approve' && ! $client->send('POST', "curation/{$type}/{$id}/sync", $token)) {
            Notification::make()->title('Đã duyệt, nhưng đồng bộ graph thất bại. Vui lòng thử lại.')->warning()->send();
        } else {
            Notification::make()->title($decision === 'approve' ? 'Đã duyệt và đồng bộ graph.' : 'Đã từ chối đề xuất.')->success()->send();
        }
        $this->refreshQueue();
    }
}

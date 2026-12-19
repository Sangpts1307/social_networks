<x-filament-panels::page>
    @if ($activePanel === 'taxonomy' && $this->hasDocumentPermission('learning.taxonomy.manage'))
    <x-filament::section heading="Taxonomy tri thức" description="Tạo topic và category nền tảng trước khi tạo tài liệu hoặc khóa học.">
        <div class="grid gap-3 lg:grid-cols-4"><label class="grid gap-2 text-sm font-medium">Mã topic <x-filament::input wire:model="newTopicCode" placeholder="engineering" /></label><label class="grid gap-2 text-sm font-medium">Tên topic <x-filament::input wire:model="newTopicName" placeholder="Kỹ thuật" /></label><label class="grid gap-2 text-sm font-medium">Mã category <x-filament::input wire:model="newCategoryCode" placeholder="backend" /></label><label class="grid gap-2 text-sm font-medium">Tên category <x-filament::input wire:model="newCategoryName" placeholder="Backend" /></label></div>
        <div class="mt-4"><x-filament::button wire:click="saveTaxonomy" icon="heroicon-o-plus">Tạo taxonomy</x-filament::button></div>
    </x-filament::section>
    @endif
    @if ($activePanel === 'create' && $this->hasDocumentPermission('learning.documents.create'))
    <x-filament::section heading="Tạo tài liệu" description="Tạo metadata và phiên bản nháp đầu tiên. Tệp PDF, DOCX hoặc XLSX được lưu private trong MinIO.">
        <div class="grid gap-3 lg:grid-cols-2">
            <label class="grid gap-2 text-sm font-medium text-gray-950 dark:text-white">Tiêu đề <x-filament::input wire:model="documentTitle" placeholder="Tên tài liệu" /></label>
            <label class="grid gap-2 text-sm font-medium text-gray-950 dark:text-white">Topic <select wire:model.live="topicId"><option value="">Chọn topic</option>@foreach ($topics as $topic)<option value="{{ $topic['id'] }}">{{ $topic['name'] }} · {{ $topic['code'] }}</option>@endforeach</select></label>
            <label class="grid gap-2 text-sm font-medium text-gray-950 dark:text-white">Category <select wire:model="categoryId"><option value="">Không chọn</option>@foreach ($this->categoriesForSelectedTopic() as $category)<option value="{{ $category['id'] }}">{{ $category['name'] }} · {{ $category['code'] }}</option>@endforeach</select></label>
            <label class="grid gap-2 text-sm font-medium text-gray-950 dark:text-white">Phòng ban sở hữu <select wire:model="documentOrgUnitId"><option value="">Không gắn phòng ban</option>@foreach ($orgUnits as $unit)<option value="{{ $unit['id'] }}">{{ $unit['name'] }}</option>@endforeach</select></label>
            <label class="grid gap-2 text-sm font-medium text-gray-950 dark:text-white">Tóm tắt <x-filament::input wire:model="summary" placeholder="Tóm tắt ngắn" /></label>
        </div>
        <div class="mt-4"><x-filament::button wire:click="save" icon="heroicon-o-plus">Tạo bản nháp</x-filament::button></div>
    </x-filament::section>
    @endif

    @if ($activePanel === 'upload' && $this->hasDocumentPermission('learning.documents.upload'))
    <x-filament::section heading="Tải tệp lên" description="Tệp được gắn vào phiên bản nháp hiện tại. Khi đã có tệp, lần tải tiếp theo tạo phiên bản mới bất biến.">
        @if (session('knowledge_documents_upload_error'))<p class="mb-4 text-sm text-danger-600">{{ session('knowledge_documents_upload_error') }}</p>@endif
        @if (session('knowledge_documents_upload_success'))<p class="mb-4 text-sm text-success-600">{{ session('knowledge_documents_upload_success') }}</p>@endif
        <form method="POST" action="{{ route('admin.knowledge-documents.upload') }}" enctype="multipart/form-data">
            @csrf
            <div class="grid gap-3 lg:grid-cols-3">
                <label class="grid gap-2 text-sm font-medium text-gray-950 dark:text-white">Tài liệu
                    <select name="document_id" required><option value="">Chọn tài liệu</option>@foreach ($documents as $document)<option value="{{ $document['id'] }}">{{ $document['title'] }}</option>@endforeach</select>
                    @error('document_id')<span class="text-sm text-danger-600">{{ $message }}</span>@enderror
                </label>
                <label class="grid gap-2 text-sm font-medium text-gray-950 dark:text-white lg:col-span-2">Tệp gốc (PDF, DOCX hoặc XLSX; tối đa 50 MB)
                    <input name="document_file" type="file" required accept=".pdf,.docx,.xlsx,application/pdf,application/vnd.openxmlformats-officedocument.wordprocessingml.document,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" />
                    @error('document_file')<span class="text-sm text-danger-600">{{ $message }}</span>@enderror
                </label>
            </div>
            <div class="mt-4"><x-filament::button type="submit" icon="heroicon-o-arrow-up-tray">Tải tệp lên</x-filament::button></div>
        </form>
    </x-filament::section>
    @endif

    <x-filament::section class="admin-table-card">
        <div x-on:keydown.escape.window="showFilters = false; showColumns = false" x-data="{ showFilters: false, showColumns: false, cols: { title: true, topic: true, scope: true, status: true, actions: true }, resetCols() { this.cols = { title: true, topic: true, scope: true, status: true, actions: true }; } }">
            <div class="admin-table-toolbar flex flex-wrap items-center justify-between gap-2 border-b border-gray-200 dark:border-white/10">
                <div class="flex items-center gap-2">
                    @if ($this->hasDocumentPermission('learning.documents.archive') && count($selectedIds) > 0)
                        <x-filament::button size="sm" color="danger" icon="heroicon-o-trash" wire:click="deleteSelected" wire:confirm="Xóa {{ count($selectedIds) }} tài liệu đã chọn khỏi danh sách và kết quả tìm kiếm?">
                            Xóa đã chọn ({{ count($selectedIds) }})
                        </x-filament::button>
                    @endif
                </div>
                <div class="flex items-center justify-end gap-2">
                    <x-filament::input.wrapper style="width: 18rem; max-width: 100%;" prefix-icon="heroicon-o-magnifying-glass"><x-filament::input wire:model.live.debounce.300ms="search" placeholder="Tên tài liệu hoặc mã tài liệu" aria-label="Tìm kiếm" /></x-filament::input.wrapper>
                    <div class="relative shrink-0" x-on:click.outside="showFilters = false"><x-filament::icon-button icon="heroicon-o-funnel" :color="$this->activeFilterCount() > 0 ? 'primary' : 'gray'" x-bind:class="showFilters ? 'admin-tool-active' : ''" x-on:click="showFilters = !showFilters; showColumns = false" tooltip="Bộ lọc" aria-label="Bộ lọc" />@if ($this->activeFilterCount() > 0)<span class="absolute -right-1 -top-2 rounded-full bg-primary-100 px-1 text-xs text-primary-700">{{ $this->activeFilterCount() }}</span>@endif
                        <div x-cloak x-show="showFilters" style="width: 34rem; max-width: calc(100vw - 2rem);" class="absolute right-0 z-30 mt-2 space-y-3 rounded-xl border border-gray-200 bg-white p-4 shadow-xl dark:border-white/10 dark:bg-gray-900">
                            <div class="flex items-center justify-between"><strong>Bộ lọc</strong><button type="button" wire:click="resetFilters" class="text-sm text-danger-600">Đặt lại</button></div>
                            <div style="display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.75rem;">
                                <label class="grid gap-1.5 text-sm">Trạng thái
                                    <select wire:model.live="status" class="block w-full rounded-lg border-gray-300 bg-white px-3 py-2 text-sm shadow-sm dark:border-white/10 dark:bg-gray-900">
                                        <option value="all">Tất cả</option>
                                        <option value="draft">Bản nháp</option>
                                        <option value="published">Đã xuất bản</option>
                                        <option value="archived">Đã lưu trữ</option>
                                    </select>
                                </label>
                                <div class="grid gap-1.5 text-sm" x-data="{ open: false, q: '' }" x-on:click.outside="open = false">
                                    <span>Phòng ban</span>
                                    <div class="relative">
                                        <button type="button" x-on:click="open = !open; q = ''" class="flex w-full items-center justify-between gap-2 rounded-lg border border-gray-300 bg-white px-3 py-2 text-left text-sm shadow-sm dark:border-white/10 dark:bg-gray-900">
                                            <span class="truncate">{{ $orgUnitFilter === 'all' ? 'Tất cả' : ($orgUnitFilter === 'internal' ? 'Nội bộ (không gắn phòng ban)' : (collect($orgUnits)->firstWhere('id', $orgUnitFilter)['name'] ?? 'Tất cả')) }}</span>
                                            <x-filament::icon icon="heroicon-m-chevron-down" class="h-4 w-4 shrink-0 text-gray-400" />
                                        </button>
                                        <div x-cloak x-show="open" class="absolute left-0 z-40 mt-1 w-full rounded-lg border border-gray-200 bg-white p-2 shadow-lg dark:border-white/10 dark:bg-gray-900">
                                            <input type="text" x-model="q" placeholder="Tìm phòng ban..." class="mb-2 block w-full rounded-md border-gray-300 px-2.5 py-1.5 text-xs dark:border-white/10 dark:bg-gray-800" />
                                            <div class="max-h-44 space-y-0.5 overflow-y-auto">
                                                <button type="button" x-show="'tất cả'.includes(q.toLowerCase())" x-on:click="$wire.set('orgUnitFilter', 'all'); open = false" class="block w-full rounded px-2.5 py-1.5 text-left text-xs hover:bg-gray-100 dark:hover:bg-white/10 {{ $orgUnitFilter === 'all' ? 'bg-primary-50 font-medium text-primary-700 dark:bg-primary-500/10 dark:text-primary-400' : '' }}">Tất cả</button>
                                                <button type="button" x-show="'nội bộ không gắn phòng ban'.includes(q.toLowerCase())" x-on:click="$wire.set('orgUnitFilter', 'internal'); open = false" class="block w-full rounded px-2.5 py-1.5 text-left text-xs hover:bg-gray-100 dark:hover:bg-white/10 {{ $orgUnitFilter === 'internal' ? 'bg-primary-50 font-medium text-primary-700 dark:bg-primary-500/10 dark:text-primary-400' : '' }}">Nội bộ (không gắn phòng ban)</button>
                                                @foreach ($orgUnits as $unit)
                                                    <button type="button" x-show="{{ \Illuminate\Support\Js::from(mb_strtolower($unit['name'])) }}.includes(q.toLowerCase())" x-on:click="$wire.set('orgUnitFilter', '{{ $unit['id'] }}'); open = false" class="block w-full truncate rounded px-2.5 py-1.5 text-left text-xs hover:bg-gray-100 dark:hover:bg-white/10 {{ $orgUnitFilter === $unit['id'] ? 'bg-primary-50 font-medium text-primary-700 dark:bg-primary-500/10 dark:text-primary-400' : '' }}">{{ $unit['name'] }}</button>
                                                @endforeach
                                            </div>
                                        </div>
                                    </div>
                                </div>
                                <div class="grid gap-1.5 text-sm" x-data="{ open: false, q: '' }" x-on:click.outside="open = false">
                                    <span>Chủ đề</span>
                                    <div class="relative">
                                        <button type="button" x-on:click="open = !open; q = ''" class="flex w-full items-center justify-between gap-2 rounded-lg border border-gray-300 bg-white px-3 py-2 text-left text-sm shadow-sm dark:border-white/10 dark:bg-gray-900">
                                            <span class="truncate">{{ $topicFilter === 'all' ? 'Tất cả' : (collect($topics)->firstWhere('id', $topicFilter)['name'] ?? 'Tất cả') }}</span>
                                            <x-filament::icon icon="heroicon-m-chevron-down" class="h-4 w-4 shrink-0 text-gray-400" />
                                        </button>
                                        <div x-cloak x-show="open" class="absolute left-0 z-40 mt-1 w-full rounded-lg border border-gray-200 bg-white p-2 shadow-lg dark:border-white/10 dark:bg-gray-900">
                                            <input type="text" x-model="q" placeholder="Tìm chủ đề..." class="mb-2 block w-full rounded-md border-gray-300 px-2.5 py-1.5 text-xs dark:border-white/10 dark:bg-gray-800" />
                                            <div class="max-h-44 space-y-0.5 overflow-y-auto">
                                                <button type="button" x-show="'tất cả'.includes(q.toLowerCase())" x-on:click="$wire.set('topicFilter', 'all'); open = false" class="block w-full rounded px-2.5 py-1.5 text-left text-xs hover:bg-gray-100 dark:hover:bg-white/10 {{ $topicFilter === 'all' ? 'bg-primary-50 font-medium text-primary-700 dark:bg-primary-500/10 dark:text-primary-400' : '' }}">Tất cả</button>
                                                @foreach ($topics as $topic)
                                                    <button type="button" x-show="{{ \Illuminate\Support\Js::from(mb_strtolower($topic['name'])) }}.includes(q.toLowerCase())" x-on:click="$wire.set('topicFilter', '{{ $topic['id'] }}'); open = false" class="block w-full truncate rounded px-2.5 py-1.5 text-left text-xs hover:bg-gray-100 dark:hover:bg-white/10 {{ $topicFilter === $topic['id'] ? 'bg-primary-50 font-medium text-primary-700 dark:bg-primary-500/10 dark:text-primary-400' : '' }}">{{ $topic['name'] }}</button>
                                                @endforeach
                                            </div>
                                        </div>
                                    </div>
                                </div>
                                <div class="grid gap-1.5 text-sm" x-data="{ open: false, q: '' }" x-on:click.outside="open = false">
                                    <span>Danh mục</span>
                                    <div class="relative">
                                        <button type="button" x-on:click="open = !open; q = ''" class="flex w-full items-center justify-between gap-2 rounded-lg border border-gray-300 bg-white px-3 py-2 text-left text-sm shadow-sm dark:border-white/10 dark:bg-gray-900">
                                            <span class="truncate">{{ $categoryFilter === 'all' ? 'Tất cả' : (collect($categories)->firstWhere('id', $categoryFilter)['name'] ?? 'Tất cả') }}</span>
                                            <x-filament::icon icon="heroicon-m-chevron-down" class="h-4 w-4 shrink-0 text-gray-400" />
                                        </button>
                                        <div x-cloak x-show="open" class="absolute left-0 z-40 mt-1 w-full rounded-lg border border-gray-200 bg-white p-2 shadow-lg dark:border-white/10 dark:bg-gray-900">
                                            <input type="text" x-model="q" placeholder="Tìm danh mục..." class="mb-2 block w-full rounded-md border-gray-300 px-2.5 py-1.5 text-xs dark:border-white/10 dark:bg-gray-800" />
                                            <div class="max-h-44 space-y-0.5 overflow-y-auto">
                                                <button type="button" x-show="'tất cả'.includes(q.toLowerCase())" x-on:click="$wire.set('categoryFilter', 'all'); open = false" class="block w-full rounded px-2.5 py-1.5 text-left text-xs hover:bg-gray-100 dark:hover:bg-white/10 {{ $categoryFilter === 'all' ? 'bg-primary-50 font-medium text-primary-700 dark:bg-primary-500/10 dark:text-primary-400' : '' }}">Tất cả</button>
                                                @foreach ($this->categoriesForFilter() as $category)
                                                    <button type="button" x-show="{{ \Illuminate\Support\Js::from(mb_strtolower($category['name'])) }}.includes(q.toLowerCase())" x-on:click="$wire.set('categoryFilter', '{{ $category['id'] }}'); open = false" class="block w-full truncate rounded px-2.5 py-1.5 text-left text-xs hover:bg-gray-100 dark:hover:bg-white/10 {{ $categoryFilter === $category['id'] ? 'bg-primary-50 font-medium text-primary-700 dark:bg-primary-500/10 dark:text-primary-400' : '' }}">{{ $category['name'] }}</button>
                                                @endforeach
                                            </div>
                                        </div>
                                    </div>
                                </div>
                                <label class="grid gap-1.5 text-sm">Phê duyệt
                                    <select wire:model.live="approvalFilter" class="block w-full rounded-lg border-gray-300 bg-white px-3 py-2 text-sm shadow-sm dark:border-white/10 dark:bg-gray-900">
                                        <option value="all">Tất cả</option>
                                        <option value="draft">Chờ duyệt</option>
                                        <option value="approved">Đã duyệt</option>
                                    </select>
                                </label>
                                <label class="grid gap-1.5 text-sm">Tệp đính kèm
                                    <select wire:model.live="fileFilter" class="block w-full rounded-lg border-gray-300 bg-white px-3 py-2 text-sm shadow-sm dark:border-white/10 dark:bg-gray-900">
                                        <option value="all">Tất cả</option>
                                        <option value="has_file">Đã có tệp</option>
                                        <option value="no_file">Chưa có tệp</option>
                                        <option value="pdf">PDF (.pdf)</option>
                                        <option value="docx">Word (.docx)</option>
                                        <option value="xlsx">Excel (.xlsx)</option>
                                    </select>
                                </label>
                            </div>
                        </div>
                    </div>
                    <div class="relative shrink-0" x-on:click.outside="showColumns = false"><x-filament::icon-button icon="heroicon-o-view-columns" color="gray" x-bind:class="showColumns ? 'admin-tool-active' : ''" x-on:click="showColumns = !showColumns; showFilters = false" tooltip="Chọn cột" aria-label="Chọn cột" />
                        <div x-cloak x-show="showColumns" class="absolute right-0 z-30 mt-2 w-56 rounded-xl border border-gray-200 bg-white p-4 shadow-xl dark:border-white/10 dark:bg-gray-900">
                            <div class="mb-3 flex items-center justify-between"><strong>Cột</strong><button type="button" x-on:click="resetCols()" class="text-sm text-danger-600">Đặt lại</button></div>
                            @foreach (['title' => 'Tài liệu', 'topic' => 'Chủ đề', 'scope' => 'Phạm vi', 'status' => 'Trạng thái', 'actions' => 'Thao tác'] as $key => $label)
                                <label class="flex items-center gap-2 py-2 text-sm"><input type="checkbox" x-model="cols.{{ $key }}" @disabled($key === 'title') class="rounded border-gray-300"><span>{{ $label }}</span></label>
                            @endforeach
                        </div>
                    </div>
                    <x-filament::icon-button class="shrink-0" icon="heroicon-o-arrow-path" color="gray" wire:click="resetFilters" tooltip="Làm mới" aria-label="Làm mới danh sách" />
                </div>
            </div>
        <div class="overflow-x-auto">
            <table class="w-full min-w-[54rem] divide-y divide-gray-200 text-left text-sm dark:divide-white/10">
                <thead class="bg-gray-50 text-xs font-semibold uppercase tracking-wide text-gray-600 dark:bg-white/5 dark:text-gray-300">
                    <tr>
                        <th class="w-10 px-4 py-3">@if ($this->hasDocumentPermission('learning.documents.archive'))<input type="checkbox" wire:click="toggleSelectPage" @checked(count($documents) > 0 && count(array_intersect($selectedIds, array_column($documents, 'id'))) === count($documents)) aria-label="Chọn tất cả trên trang" class="rounded border-gray-300">@endif</th>
                        <th style="width: 18rem; max-width: 20rem;" class="px-4 py-3">Tài liệu</th>
                        <th x-show="cols.topic" class="px-4 py-3">Chủ đề</th>
                        <th x-show="cols.scope" class="px-4 py-3">Phạm vi</th>
                        <th x-show="cols.status" class="px-4 py-3">Trạng thái</th>
                        <th x-show="cols.actions" class="w-32 px-4 py-3 text-right">Thao tác</th>
                        <th class="w-28 px-4 py-3 text-right"><span class="sr-only">Thao tác nhanh</span></th>
                    </tr>
                </thead>
                <tbody>
                    @forelse ($documents as $document)
                        <tr wire:key="doc-{{ $document['id'] }}" class="border-b border-gray-100 align-middle dark:border-white/10">
                            <td class="px-4 py-3">@if ($this->hasDocumentPermission('learning.documents.archive'))<input type="checkbox" value="{{ $document['id'] }}" wire:model.live="selectedIds" aria-label="Chọn {{ $document['title'] }}" class="rounded border-gray-300">@endif</td>
                            <td style="width: 18rem; max-width: 20rem;" class="px-4 py-3 font-medium">
                                @if ($document['current_file_id'])
                                    <a href="{{ route('admin.knowledge-documents.preview', ['documentId' => $document['id'], 'name' => $document['title']]) }}" target="_blank" rel="noopener noreferrer" title="{{ $document['title'] }}" style="display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden;" class="hover:text-primary-600 hover:underline">{{ $document['title'] }}</a>
                                @else
                                    <span title="{{ $document['title'] }}" style="display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden;">{{ $document['title'] }}</span>
                                @endif
                            </td>
                            <td x-show="cols.topic" class="px-4 py-3">{{ $document['topic_name'] }}<br><span class="text-xs text-gray-500">{{ $document['category_name'] ?? '—' }}</span></td>
                            <td x-show="cols.scope" class="px-4 py-3">{{ collect($orgUnits)->firstWhere('id', $document['org_unit_id'] ?? null)['name'] ?? 'Nội bộ' }}</td>
                            <td x-show="cols.status" class="px-4 py-3"><x-filament::badge :color="$document['document_status'] === 'published' ? 'success' : ($document['document_status'] === 'archived' ? 'gray' : 'warning')">{{ ['draft' => 'Bản nháp', 'published' => 'Đã xuất bản', 'archived' => 'Đã lưu trữ'][$document['document_status']] ?? $document['document_status'] }}</x-filament::badge></td>
                            <td x-show="cols.actions" class="px-4 py-3 text-right">
                                <div class="relative inline-block text-left" x-data="{ open: false }" x-on:click.outside="open = false" x-on:keydown.escape.window="open = false">
                                    <button type="button" x-on:click="open = !open" class="inline-flex items-center gap-1 rounded-lg border border-gray-200 px-3 py-1.5 text-sm font-medium text-gray-700 hover:border-primary-400 hover:text-primary-700 dark:border-white/10 dark:text-gray-200">
                                        <span>Thao tác</span>
                                        <x-filament::icon icon="heroicon-m-chevron-down" class="h-4 w-4 text-gray-400" />
                                    </button>
                                    <div x-cloak x-show="open" style="width: 11rem;" class="absolute right-0 z-30 mt-2 flex flex-col gap-1.5 rounded-xl border border-gray-200 bg-white p-2.5 shadow-xl dark:border-white/10 dark:bg-gray-900">
                                        @if ($this->hasDocumentPermission('learning.documents.access.manage'))<x-filament::button size="sm" color="gray" wire:click="editAccess('{{ $document['id'] }}')" x-on:click="open = false">Quyền truy cập</x-filament::button>@endif
                                        @if ($document['current_file_id'] && $document['current_version_approval_status'] === 'draft' && $this->hasDocumentPermission('learning.documents.review'))<x-filament::button size="sm" color="gray" wire:click="reviewDocument('{{ $document['id'] }}', 'approve')" x-on:click="open = false">Duyệt</x-filament::button>@endif
                                        @if ($document['current_file_id'] && $document['current_version_approval_status'] === 'approved' && $this->hasDocumentPermission('learning.documents.publish'))<x-filament::button size="sm" wire:click="updateLifecycle('{{ $document['id'] }}', 'publish')" x-on:click="open = false">Xuất bản</x-filament::button>@endif
                                        @if ($document['document_status'] === 'published' && $this->hasDocumentPermission('learning.documents.archive'))<x-filament::button size="sm" color="gray" wire:click="updateLifecycle('{{ $document['id'] }}', 'archive')" x-on:click="open = false">Lưu trữ</x-filament::button>@endif
                                        @if ($document['document_status'] === 'archived' && $this->hasDocumentPermission('learning.documents.archive'))<x-filament::button size="sm" color="gray" wire:click="updateLifecycle('{{ $document['id'] }}', 'restore')" x-on:click="open = false">Khôi phục nháp</x-filament::button>@endif
                                    </div>
                                </div>
                            </td>
                            <td class="px-4 py-3 text-right">
                                <div class="inline-flex items-center justify-end gap-1">
                                    @if ($document['current_file_id'] && $document['current_file_scan_status'] === 'clean')
                                        <x-filament::icon-button size="sm" icon="heroicon-o-eye" color="gray" tag="a" :href="route('admin.knowledge-documents.preview', ['documentId' => $document['id'], 'name' => $document['title']])" target="_blank" rel="noopener noreferrer" tooltip="Xem tài liệu" aria-label="Xem tài liệu" />
                                        <x-filament::icon-button size="sm" icon="heroicon-o-arrow-down-tray" color="gray" tag="a" :href="route('admin.knowledge-documents.file', ['documentId' => $document['id'], 'download' => 1])" tooltip="Tải xuống" aria-label="Tải xuống" />
                                    @endif
                                    @if ($this->hasDocumentPermission('learning.documents.archive'))
                                        <x-filament::icon-button size="sm" icon="heroicon-o-trash" color="danger" wire:confirm="Xóa tài liệu này khỏi danh sách và kết quả tìm kiếm?" wire:click="updateLifecycle('{{ $document['id'] }}', 'delete')" tooltip="Xóa" aria-label="Xóa" />
                                    @endif
                                </div>
                            </td>
                        </tr>
                    @empty
                        <tr><td colspan="7" class="px-4 py-12 text-center text-gray-500">Chưa có tài liệu.</td></tr>
                    @endforelse
                </tbody>
            </table>
        </div>
        </div>
    </x-filament::section>
    @if ($accessDocumentId)
    <x-filament::section heading="Quyền truy cập tài liệu" description="Quyền từ role vẫn phải phù hợp scope. Có luật Allow thì chỉ đối tượng được Allow mới truy cập; Deny được ưu tiên. Giữ một luật manage cho người quản lý để tiếp tục chỉnh quyền.">
        @foreach ($accessRules as $index => $rule)
            <div class="mb-3 flex flex-wrap items-center gap-2" wire:key="access-rule-{{ $index }}">
                <select aria-label="Hiệu lực" wire:model="accessRules.{{ $index }}.effect"><option value="allow">Cho phép</option><option value="deny">Từ chối</option></select>
                <select aria-label="Loại đối tượng" wire:model.live="accessRules.{{ $index }}.principal_type"><option value="organization">Toàn tổ chức</option><option value="department">Phòng ban</option><option value="role">Role</option><option value="user">Người dùng</option></select>
                @if ($rule['principal_type'] === 'department')
                    <select aria-label="Phòng ban được áp dụng" wire:model="accessRules.{{ $index }}.principal_id"><option value="">Chọn phòng ban</option>@foreach ($orgUnits as $unit)<option value="{{ $unit['id'] }}">{{ $unit['name'] }}</option>@endforeach</select>
                @elseif ($rule['principal_type'] === 'role')
                    <select aria-label="Vai trò được áp dụng" wire:model="accessRules.{{ $index }}.principal_id"><option value="">Chọn vai trò</option>@foreach ($accessRoles as $role)<option value="{{ $role['id'] }}">{{ $role['name'] }}</option>@endforeach</select>
                @elseif ($rule['principal_type'] === 'user')
                    <select aria-label="Người dùng được áp dụng" wire:model="accessRules.{{ $index }}.principal_id"><option value="">Chọn người dùng</option>@foreach ($accessUsers as $person)<option value="{{ $person['id'] }}">{{ $person['display_name'] }} · {{ $person['email'] }}</option>@endforeach</select>
                @endif
                <select aria-label="Mức truy cập" wire:model="accessRules.{{ $index }}.access_level"><option value="view">Chỉ xem</option><option value="download">Xem và tải</option><option value="manage">Quản lý, xem và tải</option></select>
                <input aria-label="Bắt đầu (ISO 8601 có múi giờ)" placeholder="Bắt đầu: 2026-10-19T08:00:00+07:00" wire:model="accessRules.{{ $index }}.starts_at">
                <input aria-label="Kết thúc (ISO 8601 có múi giờ)" placeholder="Kết thúc: 2026-11-19T18:00:00+07:00" wire:model="accessRules.{{ $index }}.ends_at">
                <x-filament::button color="gray" size="sm" wire:click="removeAccessRule({{ $index }})">Bỏ luật</x-filament::button>
            </div>
        @endforeach
        <p class="my-3 text-sm">Không có luật Allow: giữ phạm vi mặc định trong tổ chức. Mốc thời gian dùng ISO 8601 có múi giờ; để trống nếu không giới hạn.</p>
        <x-filament::button color="gray" wire:click="addAccessRule">Thêm luật</x-filament::button>
        <x-filament::button wire:click="saveAccessRules">Lưu quyền truy cập</x-filament::button>
    </x-filament::section>
    @endif
</x-filament-panels::page>

<x-filament-panels::page>
    <x-filament::section heading="Gộp concept trùng nghĩa" description="Tìm hai concept đã duyệt. Nguồn sẽ trở thành tên khác của đích; các liên kết trong graph được chuyển sang đích.">
        <div class="flex flex-wrap gap-2">
            <x-filament::input wire:model="conceptSearch" placeholder="Tìm tên concept" />
            <x-filament::button color="gray" wire:click="searchApproved">Tìm</x-filament::button>
        </div>
        <div class="mt-3 max-h-64 space-y-2 overflow-y-auto">
            @foreach ($approved as $item)
                <div class="flex flex-wrap items-center justify-between gap-2 rounded-lg border border-gray-200 p-2 text-sm dark:border-white/10">
                    <span>{{ $item['name'] }} <small class="text-gray-500">{{ $item['source_id'] }}</small></span>
                    <div class="flex gap-2">
                        <x-filament::button size="xs" color="gray" wire:click="$set('mergeSourceId', '{{ $item['id'] }}')">Chọn nguồn</x-filament::button>
                        <x-filament::button size="xs" color="gray" wire:click="$set('mergeTargetId', '{{ $item['id'] }}')">Chọn đích</x-filament::button>
                    </div>
                </div>
            @endforeach
        </div>
        <p class="mt-3 text-xs text-gray-500">Nguồn: {{ $mergeSourceId ?: 'chưa chọn' }} · Đích: {{ $mergeTargetId ?: 'chưa chọn' }}</p>
        <div class="mt-2"><x-filament::button wire:confirm="Gộp hai concept này trong toàn tổ chức?" wire:click="mergeConcepts">Gộp concept</x-filament::button></div>
    </x-filament::section>
    <x-filament::section heading="Concept chờ duyệt" description="Mỗi concept cần chứng cứ từ đúng nguồn và phiên bản.">
        <div class="mb-3"><x-filament::button color="gray" wire:click="refreshQueue">Làm mới</x-filament::button></div>
        <div class="space-y-3">
            @forelse ($concepts as $item)
                <div class="rounded-xl border border-gray-200 p-4 dark:border-white/10">
                    <p class="font-semibold">{{ $item['name'] }}</p>
                    <p class="text-sm">{{ $item['description'] }}</p>
                    <p class="text-sm text-gray-500">Chứng cứ: {{ $item['evidence'] ?? 'Chưa có' }}</p>
                    <p class="text-xs text-gray-500">{{ $item['source_type'] }} · {{ $item['source_id'] }} · hash {{ substr($item['source_hash'], 0, 12) }}</p>
                    <div class="mt-3 flex gap-2"><x-filament::button wire:click="decide('concepts', '{{ $item['id'] }}', 'approve')">Duyệt</x-filament::button><x-filament::button color="gray" wire:click="decide('concepts', '{{ $item['id'] }}', 'reject')">Từ chối</x-filament::button></div>
                </div>
            @empty <p class="text-sm text-gray-500">Không có concept chờ duyệt.</p> @endforelse
        </div>
    </x-filament::section>
    <x-filament::section heading="Quan hệ chờ duyệt" description="Duyệt hai concept đầu cuối trước khi duyệt quan hệ.">
        <div class="space-y-3">
            @forelse ($relations as $item)
                <div class="rounded-xl border border-gray-200 p-4 dark:border-white/10">
                    <p class="font-semibold">{{ $item['from'] }} → {{ $item['to'] }} <span class="text-sm text-gray-500">{{ $item['type'] }}</span></p>
                    <p class="text-sm">Chứng cứ: {{ $item['evidence'] }}</p>
                    <p class="text-xs text-gray-500">{{ $item['source_type'] }} · {{ $item['source_id'] }}</p>
                    <div class="mt-3 flex gap-2"><x-filament::button wire:click="decide('relations', '{{ $item['id'] }}', 'approve')">Duyệt</x-filament::button><x-filament::button color="gray" wire:click="decide('relations', '{{ $item['id'] }}', 'reject')">Từ chối</x-filament::button></div>
                </div>
            @empty <p class="text-sm text-gray-500">Không có quan hệ chờ duyệt.</p> @endforelse
        </div>
    </x-filament::section>
</x-filament-panels::page>

<?php

namespace Database\Seeders;

use App\Models\OrgUnitMembership;
use App\Models\User;
use App\Models\UserProfile;
use App\Models\UserRoleAssignment;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Hash;

class EnterpriseActivityPeopleSeeder extends Seeder
{
    public function run(): void
    {
        $org = '10000000-0000-4000-8000-000000000001';
        $units = \DB::table('org_units')->where('organization_id', $org)->whereIn('code',
            ['HR-REC', 'HR-CB', 'FIN', 'SALES-B2B', 'SALES-B2C', 'SALES-CS', 'MKT-CONTENT', 'MKT-PERF', 'ENG-PROD', 'ENG-BE', 'ENG-FE', 'ENG-DEVOPS', 'QA', 'KNOWLEDGE'])->pluck('id', 'code');
        if ($units->count() !== 14) throw new \RuntimeException('Run EnterprisePositionsSeeder first.');
        $role = \DB::table('roles')->where('code', 'member')->value('id');
        if (! $role) throw new \RuntimeException('Run RbacSeeder first.');
        $names = ['Nguyễn Minh Châu','Trần Gia Huy','Lê Ngọc Hà','Phạm Quốc Bảo','Võ Thanh Tâm','Đặng Thu Trang','Bùi Đức Anh','Hoàng Hải Yến','Đỗ Khánh Linh','Ngô Tuấn Kiệt','Mai Phương Thảo','Lý Minh Khang','Phan Nhật Anh','Dương Quỳnh Mai','Tạ Hoàng Long','Cao Mỹ Duyên','Hồ Quốc Việt','Vũ Bảo Ngọc','Trịnh Anh Tú','Đinh Thảo Vy'];
        $jobs = ['HR-REC'=>'Chuyên viên tuyển dụng','HR-CB'=>'Chuyên viên nhân sự','FIN'=>'Kế toán viên','SALES-B2B'=>'Chuyên viên kinh doanh B2B','SALES-B2C'=>'Chuyên viên kinh doanh','SALES-CS'=>'Chuyên viên chăm sóc khách hàng','MKT-CONTENT'=>'Biên tập nội dung','MKT-PERF'=>'Chuyên viên marketing số','ENG-PROD'=>'Chuyên viên sản phẩm','ENG-BE'=>'Kỹ sư backend','ENG-FE'=>'Kỹ sư frontend','ENG-DEVOPS'=>'Kỹ sư hạ tầng','QA'=>'Kỹ sư kiểm thử','KNOWLEDGE'=>'Chuyên viên quản trị tri thức'];
        $codes = array_keys($jobs);
        for ($i = 1; $i <= 84; $i++) {
            $unitCode = $codes[($i - 1) % count($codes)];
            $id = sprintf('35000000-0000-4000-8000-%012d', $i);
            $user = User::query()->firstOrCreate(['organization_id'=>$org, 'email'=>sprintf('employee%03d@demo.internal', $i)], [
                'id'=>$id, 'primary_org_unit_id'=>$units[$unitCode], 'employee_code'=>sprintf('DEMO-%03d', $i),
                'display_name'=>$names[($i - 1) % count($names)].' '.sprintf('%02d', intdiv($i - 1, count($names)) + 1),
                'password_hash'=>Hash::make(bin2hex(random_bytes(24))), 'status'=>'active', 'must_change_password_at'=>now(),
            ]);
            UserProfile::query()->firstOrCreate(['user_id'=>$user->id], ['job_title'=>$jobs[$unitCode], 'location'=>'TP. Hồ Chí Minh', 'skills'=>[$jobs[$unitCode]]]);
            OrgUnitMembership::query()->firstOrCreate(['org_unit_id'=>$units[$unitCode], 'user_id'=>$user->id], ['organization_id'=>$org, 'membership_type'=>'member', 'is_primary'=>true, 'joined_at'=>now()->subDays(90 + $i)]);
            UserRoleAssignment::query()->firstOrCreate(['organization_id'=>$org, 'user_id'=>$user->id, 'role_id'=>$role, 'scope_type'=>'organization', 'org_unit_id'=>null], ['include_descendants'=>false, 'assigned_at'=>now()]);
        }
    }
}

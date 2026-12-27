import { userAuth } from '@kit.UserAuthenticationKit';
import { http } from '@kit.NetworkKit';
import { wifiManager, connection, socket } from '@kit.ConnectivityKit';
import { abilityAccessCtrl, common } from '@kit.AbilityKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { preferences } from '@kit.ArkData';
import { util } from '@kit.ArkTS';

const DOMAIN = 0x0000;
const TAG = 'RemoteUnlock';
const PREF_NAME = 'rfu_czqu_pcs_v1';
const DEFAULT_API_KEY = '1234';
const SPP_UUID = '00001101-0000-1000-8000-00805f9b34fb';

type ThemeStyle = 'light' | 'dark' | 'ocean' | 'aurora' | 'sunset' | 'custom';
type LangCode = 'vi' | 'en' | 'zh';

interface BtDeviceItem {
  name: string;
  address: string;
}

interface SavedAccount {
  id: string;
  username: string;
  password: string;
}

interface SavedPc {
  id: string;
  name: string;
  connMode: 'wifi' | 'bluetooth' | 'manual';
  ip: string;
  port: string;
  btAddress: string;
  accounts: SavedAccount[];
}

@Entry
@Component
struct Index {
  @State savedPcs: SavedPc[] = [];
  @State selectedPcId: string = '';
  @State selectedAccountId: string = '';

  @State showDrawer: boolean = false;
  @State activeTab: 'scan' | 'storage' | 'unlock' | 'settings' = 'unlock';

  // Cai dat giao dien & ngon ngu
  @State isDarkMode: boolean = false;
  @State themeStyle: ThemeStyle = 'light';
  @State customBgUri: string = '';
  @State lang: LangCode = 'vi';
  @State autoUnlockOnLaunch: boolean = false;

  // Phan Quet / Them PC
  @State scanMode: 'wifi' | 'bluetooth' | 'manual' = 'wifi';
  @State manualName: string = '';
  @State pcIp: string = '192.168.1.100';
  @State pcPort: string = '2091';
  @State btAddress: string = '';

  @State isScanning: boolean = false;
  @State scanProgress: string = '';
  @State foundIps: string[] = [];
  @State btDevices: BtDeviceItem[] = [];

  // Popup them tai khoan cho 1 PC
  @State addAccountForPcId: string | null = null;
  @State newUsername: string = '';
  @State newPassword: string = '';
  @State showNewPassword: boolean = false;

  // Xac thuc sinh trac hoc
  @State authMode: 'both' | 'fingerprint' | 'face' = 'both';
  @State isBusy: boolean = false;
  @State isWaitingForPc: boolean = false;
  @State waitRemainingSec: number = 10;
  @State countdownAction: 'shutdown' | 'lock' | null = null;
  @State countdownSec: number = 5;
  @State fallbackAction: 'unlock' | 'shutdown' | 'lock' | null = null;
  @State swipeOffsetY: number = 0;
  @State hideSwipeCenter: boolean = false;

  private pref: preferences.Preferences | null = null;
  private jwtToken: string = '';
  private cancelWaitRequested: boolean = false;
  private waitTimerId: number = -1;
  private countdownTimerId: number = -1;

  private t(vi: string, en: string, zh: string): string {
    if (this.lang === 'en') {
      return en;
    }
    if (this.lang === 'zh') {
      return zh;
    }
    return vi;
  }

  private isLight(): boolean {
    return this.themeStyle === 'light';
  }

  private getGradientColors(): Array<[ResourceColor, number]> {
    if (this.themeStyle === 'light') {
      return [['#FFFFFF', 0.0], ['#F3F7FF', 1.0]];
    }
    if (this.themeStyle === 'dark') {
      return [['#000000', 0.0], ['#0A0B0E', 1.0]];
    }
    if (this.themeStyle === 'ocean') {
      return [['#071A33', 0.0], ['#0F3D66', 0.55], ['#145A80', 1.0]];
    }
    if (this.themeStyle === 'aurora') {
      return [['#180D36', 0.0], ['#241B57', 0.5], ['#0F4C5C', 1.0]];
    }
    return [['#260C28', 0.0], ['#4F1D36', 0.55], ['#7A332A', 1.0]];
  }

  private getWatermarkColor(): string {
    if (this.themeStyle === 'light') {
      return '#120A59F7';
    }
    if (this.themeStyle === 'ocean') {
      return '#1C7AD7FF';
    }
    if (this.themeStyle === 'aurora') {
      return '#1CB892FF';
    }
    if (this.themeStyle === 'sunset') {
      return '#1CFF9E6D';
    }
    return '#14FFFFFF';
  }

  private bgCard(): string {
    if (this.isLight()) {
      return '#E6F5F7FA';
    }
    if (this.themeStyle === 'dark') {
      return '#E616181D';
    }
    return '#4D000000';
  }

  private bgCardSelected(): string {
    if (this.isLight()) {
      return '#E6E8F0FE';
    }
    if (this.themeStyle === 'dark') {
      return '#E6152540';
    }
    return '#700A59F7';
  }

  private bgInput(): string {
    if (this.isLight()) {
      return '#FFFFFF';
    }
    if (this.themeStyle === 'dark') {
      return '#23262E';
    }
    return '#33FFFFFF';
  }

  private bgSubBtn(): string {
    if (this.isLight()) {
      return '#EEF2F8';
    }
    if (this.themeStyle === 'dark') {
      return '#23262E';
    }
    return '#33FFFFFF';
  }

  private bgModal(): string {
    if (this.isLight()) {
      return '#FFFFFF';
    }
    if (this.themeStyle === 'dark') {
      return '#1C1E24';
    }
    return '#192233';
  }

  private textPrimary(): string {
    return this.isLight() ? '#000000' : '#FFFFFF';
  }

  private textSecondary(): string {
    return this.isLight() ? '#555555' : '#C8D0DC';
  }

  private textPlaceholder(): string {
    return this.isLight() ? '#888888' : '#9AA3B2';
  }

  private accentColor(): string {
    return this.isLight() ? '#0A59F7' : '#4C8DFF';
  }

  private getSwipeOpacity(): number {
    if (this.hideSwipeCenter) {
      return 0;
    }
    const dist = Math.abs(this.swipeOffsetY);
    if (dist <= 30) {
      return 1;
    }
    return Math.max(0, 1 - (dist - 30) / 35);
  }

  private restoreSwipeCenter(): void {
    this.getUIContext().animateTo({ duration: 260, curve: Curve.FastOutSlowIn }, () => {
      this.hideSwipeCenter = false;
      this.swipeOffsetY = 0;
    });
  }

  private showToast(msg: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({
        message: msg,
        duration: 2000,
        bottom: 60
      });
    } catch (err) {
      hilog.warn(DOMAIN, TAG, `showToast failed: ${JSON.stringify(err)}`);
    }
  }

  async aboutToAppear(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      this.pref = await preferences.getPreferences(context, PREF_NAME);
      const rawPcs = (await this.pref.get('savedPcs', '[]')) as string;
      const parsed = JSON.parse(rawPcs) as SavedPc[];
      if (Array.isArray(parsed)) {
        this.savedPcs = parsed;
      }
      this.selectedPcId = (await this.pref.get('selectedPcId', '')) as string;
      this.selectedAccountId = (await this.pref.get('selectedAccountId', '')) as string;
      this.autoUnlockOnLaunch = (await this.pref.get('autoUnlockOnLaunch', false)) as boolean;

      this.customBgUri = (await this.pref.get('customBgUri', '')) as string;
      const savedTheme = (await this.pref.get('themeStyle', 'light')) as string;
      if (savedTheme === 'light' || savedTheme === 'dark' || savedTheme === 'ocean' || savedTheme === 'aurora' || savedTheme === 'sunset' || savedTheme === 'custom') {
        this.themeStyle = savedTheme;
      }

      const savedLang = (await this.pref.get('lang', 'vi')) as string;
      if (savedLang === 'vi' || savedLang === 'en' || savedLang === 'zh') {
        this.lang = savedLang;
      }

      if (this.savedPcs.length > 0 && !this.getSelectedPc()) {
        this.selectedPcId = this.savedPcs[0].id;
      }

      try {
        const atManager = abilityAccessCtrl.createAtManager();
        await atManager.requestPermissionsFromUser(context, ['ohos.permission.ACCESS_BLUETOOTH']);
      } catch (permErr) {
        hilog.warn(DOMAIN, TAG, `Initial permission request warn: ${JSON.stringify(permErr)}`);
      }

      if (this.autoUnlockOnLaunch && this.getSelectedPc() && this.getSelectedAccount(this.getSelectedPc())) {
        setTimeout(() => {
          this.startFingerprintAuth('unlock');
        }, 400);
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, `Load prefs failed: ${JSON.stringify(err)}`);
    }
  }

  private async saveState(): Promise<void> {
    if (!this.pref) {
      return;
    }
    try {
      await this.pref.put('savedPcs', JSON.stringify(this.savedPcs));
      await this.pref.put('selectedPcId', this.selectedPcId);
      await this.pref.put('selectedAccountId', this.selectedAccountId);
      await this.pref.put('themeStyle', this.themeStyle);
      await this.pref.put('customBgUri', this.customBgUri);
      await this.pref.put('autoUnlockOnLaunch', this.autoUnlockOnLaunch);
      await this.pref.put('lang', this.lang);
      await this.pref.flush();
    } catch (err) {
      hilog.error(DOMAIN, TAG, `Save prefs failed: ${JSON.stringify(err)}`);
    }
  }

  private getSelectedPc(): SavedPc | undefined {
    return this.savedPcs.find((p: SavedPc) => p.id === this.selectedPcId);
  }

  private getSelectedAccount(pc: SavedPc | undefined): SavedAccount | undefined {
    if (!pc || pc.accounts.length === 0) {
      return undefined;
    }
    const found = pc.accounts.find((a: SavedAccount) => a.id === this.selectedAccountId);
    return found ? found : pc.accounts[0];
  }

  private addAndSelectPc(
    name: string,
    connMode: 'wifi' | 'bluetooth' | 'manual',
    ip: string,
    port: string,
    btAddress: string
  ): void {
    const existing = this.savedPcs.find((p: SavedPc) =>
      connMode === 'bluetooth' ? p.btAddress === btAddress : (p.ip === ip && p.port === port)
    );
    if (existing) {
      this.selectedPcId = existing.id;
      this.activeTab = 'storage';
      this.saveState();
      this.showToast(this.t(`Đã chọn lại ${existing.name}`, `Selected ${existing.name}`, `已选择 ${existing.name}`));
      return;
    }

    const newPc: SavedPc = {
      id: `pc_${Date.now()}`,
      name: name,
      connMode: connMode,
      ip: ip.trim(),
      port: port.trim() || '2091',
      btAddress: btAddress.trim(),
      accounts: []
    };
    this.savedPcs = [...this.savedPcs, newPc];
    this.selectedPcId = newPc.id;
    this.selectedAccountId = '';
    this.activeTab = 'storage';
    this.saveState();
    this.showToast(this.t(`Đã lưu ${newPc.name}. Bấm ⋮ để thêm tài khoản!`, `Saved ${newPc.name}. Tap ⋮ to add account!`, `已保存 ${newPc.name}，点击 ⋮ 添加账户！`));
  }

  private removePc(pcId: string): void {
    this.savedPcs = this.savedPcs.filter((p: SavedPc) => p.id !== pcId);
    if (this.selectedPcId === pcId) {
      this.selectedPcId = this.savedPcs.length > 0 ? this.savedPcs[0].id : '';
      this.selectedAccountId = '';
    }
    this.saveState();
    this.showToast(this.t('Đã xóa PC', 'PC removed', '已删除电脑'));
  }

  private saveNewAccount(): void {
    if (!this.addAccountForPcId) {
      return;
    }
    if (!this.newUsername.trim() || !this.newPassword) {
      this.showToast(this.t('Vui lòng nhập đầy đủ User và Mật khẩu!', 'Please enter Username and Password!', '请输入完整的用户名和密码！'));
      return;
    }

    const newAcc: SavedAccount = {
      id: `acc_${Date.now()}`,
      username: this.newUsername.trim(),
      password: this.newPassword
    };

    const updatedList: SavedPc[] = this.savedPcs.map((pc: SavedPc) => {
      if (pc.id === this.addAccountForPcId) {
        const updatedPc: SavedPc = {
          id: pc.id,
          name: pc.name,
          connMode: pc.connMode,
          ip: pc.ip,
          port: pc.port,
          btAddress: pc.btAddress,
          accounts: [...pc.accounts, newAcc]
        };
        return updatedPc;
      }
      return pc;
    });

    this.savedPcs = updatedList;
    this.selectedPcId = this.addAccountForPcId;
    this.selectedAccountId = newAcc.id;
    this.addAccountForPcId = null;
    this.newUsername = '';
    this.newPassword = '';
    this.showNewPassword = false;
    this.saveState();
    this.showToast(this.t(`Đã thêm tài khoản ${newAcc.username}`, `Added account ${newAcc.username}`, `已添加账户 ${newAcc.username}`));
  }

  private removeAccount(pcId: string, accId: string): void {
    this.savedPcs = this.savedPcs.map((pc: SavedPc) => {
      if (pc.id === pcId) {
        const updatedPc: SavedPc = {
          id: pc.id,
          name: pc.name,
          connMode: pc.connMode,
          ip: pc.ip,
          port: pc.port,
          btAddress: pc.btAddress,
          accounts: pc.accounts.filter((a: SavedAccount) => a.id !== accId)
        };
        return updatedPc;
      }
      return pc;
    });
    if (this.selectedAccountId === accId) {
      this.selectedAccountId = '';
    }
    this.saveState();
    this.showToast(this.t('Đã xóa tài khoản', 'Account removed', '已删除账户'));
  }

  private getSubnetPrefix(): string {
    try {
      const ipInfo = wifiManager.getIpInfo();
      const ipInt = ipInfo.ipAddress;
      if (ipInt && ipInt !== 0) {
        const b1 = (ipInt >>> 24) & 0xff;
        const b2 = (ipInt >>> 16) & 0xff;
        const b3 = (ipInt >>> 8) & 0xff;
        return `${b1}.${b2}.${b3}`;
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, `wifiManager.getIpInfo unavailable: ${JSON.stringify(err)}`);
    }

    const parts = this.pcIp.trim().split('.');
    if (parts.length === 4) {
      return `${parts[0]}.${parts[1]}.${parts[2]}`;
    }
    return '192.168.1';
  }

  private async probeRfuHost(ip: string, port: string): Promise<boolean> {
    const req = http.createHttp();
    try {
      const res = await req.request(`https://${ip}:${port}/api/v1`, {
        method: http.RequestMethod.GET,
        remoteValidation: 'skip',
        connectTimeout: 650,
        readTimeout: 650
      });
      return res.responseCode > 0;
    } catch (_err) {
      return false;
    } finally {
      req.destroy();
    }
  }

  private async scanForLaptop(): Promise<void> {
    if (this.isScanning || this.isBusy) {
      return;
    }
    this.isScanning = true;
    this.foundIps = [];

    const subnet = this.getSubnetPrefix();
    const port = this.pcPort.trim() || '2091';

    const batchSize = 25;
    for (let start = 1; start <= 254; start += batchSize) {
      const end = Math.min(start + batchSize - 1, 254);
      this.scanProgress = this.t(`Đang quét ${subnet}.${start}-${end}...`, `Scanning ${subnet}.${start}-${end}...`, `正在扫描 ${subnet}.${start}-${end}...`);

      const tasks: Promise<void>[] = [];
      for (let i = start; i <= end; i++) {
        const targetIp = `${subnet}.${i}`;
        tasks.push(
          this.probeRfuHost(targetIp, port).then((alive: boolean) => {
            if (alive) {
              this.foundIps = [...this.foundIps, targetIp];
            }
          })
        );
      }
      await Promise.all(tasks);
    }

    this.isScanning = false;
    this.scanProgress = '';
    if (this.foundIps.length > 0) {
      this.showToast(this.t(`Tìm thấy ${this.foundIps.length} PC, bấm để lưu!`, `Found ${this.foundIps.length} PC(s), tap to save!`, `发现 ${this.foundIps.length} 台电脑，点击保存！`));
    } else {
      this.showToast(this.t(`Không tìm thấy máy mở cổng ${port}`, `No PC found on port ${port}`, `未发现开放端口 ${port} 的电脑`));
    }
  }

  private async scanBluetoothPaired(): Promise<void> {
    if (this.isScanning || this.isBusy) {
      return;
    }
    this.isScanning = true;
    this.btDevices = [];

    try {
      const context = getContext(this) as common.UIAbilityContext;
      const atManager = abilityAccessCtrl.createAtManager();
      await atManager.requestPermissionsFromUser(context, ['ohos.permission.ACCESS_BLUETOOTH']);

      const pairedAddrs: Array<string> = connection.getPairedDevices();
      const list: BtDeviceItem[] = [];
      for (let i = 0; i < pairedAddrs.length; i++) {
        const addr = pairedAddrs[i];
        let devName = addr;
        try {
          const remoteName = connection.getRemoteDeviceName(addr);
          if (remoteName && remoteName.length > 0) {
            devName = remoteName;
          }
        } catch (_e) {
          // fallback
        }
        list.push({ name: devName, address: addr });
      }
      this.btDevices = list;
      if (list.length > 0) {
        this.showToast(this.t(`Tìm thấy ${list.length} thiết bị, bấm để lưu!`, `Found ${list.length} device(s), tap to save!`, `发现 ${list.length} 个设备，点击保存！`));
      } else {
        this.showToast(this.t('Chưa có thiết bị Bluetooth nào ghép nối', 'No paired Bluetooth devices found', '暂无已配对的蓝牙设备'));
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, `Bluetooth scan error: ${JSON.stringify(err)}`);
      this.showToast(this.t('Hãy bật Bluetooth và cấp quyền trong Cài đặt', 'Enable Bluetooth & grant permission in Settings', '请开启蓝牙并在设置中授予权限'));
    } finally {
      this.isScanning = false;
    }
  }

  private has3DFace(): boolean {
    try {
      userAuth.getAvailableStatus(userAuth.UserAuthType.FACE, userAuth.AuthTrustLevel.ATL4);
      return true;
    } catch (err) {
      hilog.info(DOMAIN, TAG, `3D Face (ATL4) not available: ${JSON.stringify(err)}`);
      return false;
    }
  }

  private startFingerprintAuth(action: 'unlock' | 'shutdown' | 'lock'): void {
    if (this.isBusy || this.isScanning) {
      return;
    }
    const pc = this.getSelectedPc();
    if (!pc) {
      this.restoreSwipeCenter();
      this.showToast(this.t('Chưa chọn PC! Mở menu ☰ để quét hoặc chọn PC.', 'No PC selected! Open ☰ menu to scan/select PC.', '未选择电脑！请打开 ☰ 菜单扫描或选择电脑。'));
      return;
    }
    const acc = this.getSelectedAccount(pc);
    if (action === 'unlock' && !acc) {
      this.restoreSwipeCenter();
      this.showToast(this.t('PC này chưa có tài khoản! Vào mục Lưu trữ bấm ⋮ để thêm.', 'No account on this PC! Go to Storage and tap ⋮.', '该电脑暂无账户！请到存储页面点击 ⋮ 添加。'));
      return;
    }

    if (this.authMode === 'face') {
      this.runSingleAuth(action, userAuth.UserAuthType.FACE, userAuth.AuthTrustLevel.ATL1, false);
      return;
    }
    if (this.authMode === 'fingerprint') {
      this.runSingleAuth(action, userAuth.UserAuthType.FINGERPRINT, userAuth.AuthTrustLevel.ATL1, false);
      return;
    }

    if (this.has3DFace()) {
      this.runSingleAuth(action, userAuth.UserAuthType.FACE, userAuth.AuthTrustLevel.ATL4, true);
    } else {
      this.runSingleAuth(action, userAuth.UserAuthType.FINGERPRINT, userAuth.AuthTrustLevel.ATL1, false);
    }
  }

  private runSingleAuth(
    action: 'unlock' | 'shutdown' | 'lock',
    authType: userAuth.UserAuthType,
    trustLevel: userAuth.AuthTrustLevel,
    askFallbackOnFail: boolean
  ): void {
    try {
      const challenge = new Uint8Array([
        Date.now() & 0xff,
        (Date.now() >> 8) & 0xff,
        0x42, 0x7a, 0x19, 0x88, 0x5c, 0x31
      ]);

      const isFace = authType === userAuth.UserAuthType.FACE;
      const modeLabel = isFace ? this.t('khuôn mặt', 'Face', '人脸') : this.t('vân tay', 'Fingerprint', '指纹');

      const authParam: userAuth.AuthParam = {
        challenge: challenge,
        authType: [authType],
        authTrustLevel: trustLevel
      };

      const widgetParam: userAuth.WidgetParam = {
        title: action === 'unlock'
          ? this.t(`Quét ${modeLabel} để mở khóa Windows`, `Scan ${modeLabel} to unlock Windows`, `验证${modeLabel}以解锁 Windows`)
          : action === 'lock'
            ? this.t(`Quét ${modeLabel} để khóa Windows`, `Scan ${modeLabel} to lock Windows`, `验证${modeLabel}以锁定 Windows`)
            : this.t(`Quét ${modeLabel} để tắt máy Windows`, `Scan ${modeLabel} to shutdown Windows`, `验证${modeLabel}以关闭 Windows`)
      };

      const authInstance = userAuth.getUserAuthInstance(authParam, widgetParam);

      authInstance.on('result', {
        onResult: (result: userAuth.UserAuthResult) => {
          hilog.info(DOMAIN, TAG, `UserAuth result: ${JSON.stringify(result)}`);
          if (result.result === userAuth.UserAuthResultCode.SUCCESS) {
            this.restoreSwipeCenter();
            const pc = this.getSelectedPc();
            if (!pc) {
              return;
            }
            if (action === 'shutdown') {
              this.startActionCountdown('shutdown', pc, this.getSelectedAccount(pc));
            } else if (pc.connMode === 'bluetooth') {
              this.sendViaBluetooth(pc, this.getSelectedAccount(pc), action);
            } else {
              this.sendToRFU(pc, this.getSelectedAccount(pc), action);
            }
          } else if (askFallbackOnFail) {
            setTimeout(() => {
              this.fallbackAction = action;
            }, 250);
          } else {
            this.restoreSwipeCenter();
            this.showToast(this.t(`Vân tay thất bại (mã: ${result.result})`, `Fingerprint failed (code: ${result.result})`, `指纹验证失败 (错误码: ${result.result})`));
          }
        }
      });

      authInstance.start();
    } catch (err) {
      hilog.error(DOMAIN, TAG, `Biometric auth error: ${JSON.stringify(err)}`);
      if (askFallbackOnFail) {
        setTimeout(() => {
          this.fallbackAction = action;
        }, 250);
      } else {
        this.restoreSwipeCenter();
        this.showToast(this.t(`Lỗi khởi tạo vân tay: ${JSON.stringify(err)}`, `Biometric error: ${JSON.stringify(err)}`, `生物识别启动失败: ${JSON.stringify(err)}`));
      }
    }
  }

  private sendViaBluetooth(pc: SavedPc, acc: SavedAccount | undefined, action: 'unlock' | 'shutdown' | 'lock'): void {
    this.isBusy = true;
    const sppOption: socket.SppOptions = {
      uuid: SPP_UUID,
      secure: true,
      type: socket.SppType.SPP_RFCOMM
    };

    try {
      socket.sppConnect(pc.btAddress, sppOption, (err, socketId: number) => {
        if (err) {
          hilog.error(DOMAIN, TAG, `sppConnect failed: ${JSON.stringify(err)}`);
          this.showToast(this.t('Kết nối Bluetooth thất bại', 'Bluetooth connection failed', '蓝牙连接失败'));
          this.isBusy = false;
          return;
        }

        try {
          const payload = JSON.stringify({
            action: action,
            username: acc ? acc.username : '',
            password: acc ? acc.password : '',
            token: DEFAULT_API_KEY
          }) + '\n';
          const encoder = new util.TextEncoder();
          const bytes = encoder.encodeInto(payload);
          socket.sppWrite(socketId, bytes.buffer);
          this.showToast(
            action === 'unlock'
              ? this.t('Đăng nhập thành công!', 'Login succeeded!', '登录成功！')
              : action === 'lock'
                ? this.t('Khóa thành công!', 'Locked PC!', '锁屏成功！')
                : this.t('Đang tắt máy Windows!', 'Shutting down Windows!', '正在关闭 Windows！')
          );
        } catch (writeErr) {
          hilog.error(DOMAIN, TAG, `sppWrite failed: ${JSON.stringify(writeErr)}`);
          this.showToast(this.t('Gửi dữ liệu Bluetooth thất bại', 'Bluetooth send failed', '蓝牙发送数据失败'));
        } finally {
          try {
            socket.sppCloseClientSocket(socketId);
          } catch (_closeErr) {
            // ignore
          }
          this.isBusy = false;
        }
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, `Bluetooth exception: ${JSON.stringify(err)}`);
      this.showToast(this.t('Lỗi Bluetooth', 'Bluetooth error', '蓝牙异常'));
      this.isBusy = false;
    }
  }

  private async loginAndGetToken(pc: SavedPc, acc: SavedAccount): Promise<string> {
    const req = http.createHttp();
    const url = `https://${pc.ip}:${pc.port}/api/v1/login`;
    try {
      const res = await req.request(url, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' },
        extraData: JSON.stringify({
          username: acc.username,
          password: acc.password
        }),
        remoteValidation: 'skip',
        connectTimeout: 5000,
        readTimeout: 5000
      });
      if (res.responseCode >= 200 && res.responseCode < 300) {
        const parsed = JSON.parse(res.result as string) as Record<string, Object>;
        const dataField = parsed['data'];
        if (typeof dataField === 'string') {
          this.jwtToken = dataField;
        } else if (dataField && typeof dataField === 'object') {
          const dataObj = dataField as Record<string, Object>;
          if (typeof dataObj['token'] === 'string') {
            this.jwtToken = dataObj['token'] as string;
          }
        } else if (typeof parsed['token'] === 'string') {
          this.jwtToken = parsed['token'] as string;
        }
        return this.jwtToken;
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, `Login error: ${JSON.stringify(err)}`);
    } finally {
      req.destroy();
    }
    return '';
  }

  private async doRfuPost(
    pc: SavedPc,
    acc: SavedAccount | undefined,
    action: 'unlock' | 'shutdown' | 'lock',
    token: string,
    timeoutMs: number = 5000
  ): Promise<http.HttpResponse> {
    const httpRequest = http.createHttp();
    const base = `https://${pc.ip}:${pc.port}/api/v1`;
    const url = action === 'unlock'
      ? `${base}/unlock`
      : action === 'lock'
        ? `${base}/control-pc/lock/`
        : `${base}/control-pc/shutdown/`;

    const headers: Record<string, string> = {
      'Content-Type': 'application/json'
    };
    if (token.length > 0) {
      headers['Authorization'] = `Bearer ${token}`;
    }

    const bodyData = action === 'unlock'
      ? JSON.stringify({
          username: acc ? acc.username : '',
          password: acc ? acc.password : ''
        })
      : JSON.stringify({});

    try {
      return await httpRequest.request(url, {
        method: http.RequestMethod.POST,
        header: headers,
        extraData: bodyData,
        remoteValidation: 'skip',
        connectTimeout: timeoutMs,
        readTimeout: timeoutMs
      });
    } finally {
      httpRequest.destroy();
    }
  }

  private delayMs(ms: number): Promise<void> {
    return new Promise<void>((resolve) => {
      setTimeout(() => {
        resolve();
      }, ms);
    });
  }

  private startActionCountdown(
    action: 'shutdown' | 'lock',
    pc: SavedPc,
    acc: SavedAccount | undefined
  ): void {
    if (this.countdownTimerId !== -1) {
      clearInterval(this.countdownTimerId);
      this.countdownTimerId = -1;
    }
    this.isBusy = true;
    this.countdownAction = action;
    this.countdownSec = 5;

    this.countdownTimerId = setInterval(() => {
      if (this.countdownSec > 1) {
        this.countdownSec -= 1;
      } else {
        if (this.countdownTimerId !== -1) {
          clearInterval(this.countdownTimerId);
          this.countdownTimerId = -1;
        }
        this.countdownAction = null;
        if (pc.connMode === 'bluetooth') {
          this.sendViaBluetooth(pc, acc, action);
        } else {
          this.sendToRFU(pc, acc, action);
        }
      }
    }, 1000);
  }

  private cancelWaitingForPc(): void {
    this.cancelWaitRequested = true;
    if (this.waitTimerId !== -1) {
      clearInterval(this.waitTimerId);
      this.waitTimerId = -1;
    }
    if (this.countdownTimerId !== -1) {
      clearInterval(this.countdownTimerId);
      this.countdownTimerId = -1;
    }
    const prevCountdown = this.countdownAction;
    this.isWaitingForPc = false;
    this.countdownAction = null;
    this.isBusy = false;
    if (prevCountdown === 'shutdown') {
      this.showToast(this.t('Đã hủy lệnh tắt máy', 'Shutdown canceled', '已取消关机指令'));
    } else if (prevCountdown === 'lock') {
      this.showToast(this.t('Đã hủy lệnh khóa máy', 'Lock canceled', '已取消锁屏指令'));
    } else {
      this.showToast(this.t('Đã hủy lệnh chờ', 'Command canceled', '已取消等待指令'));
    }
  }

  private async sendToRFU(pc: SavedPc, acc: SavedAccount | undefined, action: 'unlock' | 'shutdown' | 'lock'): Promise<void> {
    this.cancelWaitRequested = false;

    const initialToken = this.jwtToken.length > 0 ? this.jwtToken : DEFAULT_API_KEY;
    const deadline = Date.now() + 10000;
    let lastResponse: http.HttpResponse | null = null;
    let connected = false;

    try {
      while (!this.cancelWaitRequested) {
        try {
          let response = await this.doRfuPost(pc, acc, action, initialToken, 1500);
          if (this.cancelWaitRequested) {
            return;
          }

          if (response.responseCode === 401 && acc) {
            const newToken = await this.loginAndGetToken(pc, acc);
            if (this.cancelWaitRequested) {
              return;
            }
            if (newToken.length > 0) {
              response = await this.doRfuPost(pc, acc, action, newToken, 2000);
            }
          }

          lastResponse = response;
          connected = true;
          break;
        } catch (_connErr) {
          if (this.cancelWaitRequested) {
            return;
          }
          // Chi cho 10s doi voi lenh mo khoa (unlock); khoa may / tat may gui ngay khong doi
          if (action !== 'unlock') {
            this.showToast(this.t('Không kết nối được tới máy tính', 'Cannot connect to PC', '无法连接到电脑'));
            return;
          }
          const remainingMs = deadline - Date.now();
          if (remainingMs <= 0) {
            break;
          }

          // Chay ngam cho may tinh len trong 10s (khong khoa thao tac giao dien)
          if (!this.isWaitingForPc) {
            this.waitRemainingSec = Math.max(1, Math.ceil(remainingMs / 1000));
            this.isWaitingForPc = true;
            if (this.waitTimerId !== -1) {
              clearInterval(this.waitTimerId);
            }
            this.waitTimerId = setInterval(() => {
              const left = Math.max(0, Math.ceil((deadline - Date.now()) / 1000));
              this.waitRemainingSec = left;
            }, 250);
          }

          await this.delayMs(Math.min(1000, remainingMs));
        }
      }

      if (this.waitTimerId !== -1) {
        clearInterval(this.waitTimerId);
        this.waitTimerId = -1;
      }
      this.isWaitingForPc = false;

      if (this.cancelWaitRequested) {
        return;
      }

      if (!connected || !lastResponse) {
        this.showToast(this.t('Quá 10s máy chưa lên — đã hủy lệnh', 'Timed out after 10s — canceled', '超过 10 秒电脑未响应 — 已取消'));
        return;
      }

      if (lastResponse.responseCode >= 200 && lastResponse.responseCode < 300) {
        this.showToast(
          action === 'unlock'
            ? this.t('Đăng nhập thành công!', 'Login succeeded!', '登录成功！')
            : action === 'lock'
              ? this.t('Khóa thành công!', 'Locked PC!', '锁屏成功！')
              : this.t('Đang tắt máy Windows!', 'Shutting down Windows!', '正在关闭 Windows！')
        );
      } else if (lastResponse.responseCode === 401) {
        this.showToast(
          action === 'unlock'
            ? this.t('Đăng nhập thất bại: Sai user hoặc mật khẩu Windows', 'Login failed: Invalid Windows credentials', '登录失败：Windows 用户名或密码错误')
            : action === 'lock'
              ? this.t('Khóa thất bại: Sai thông tin xác thực', 'Lock failed: Unauthorized', '锁屏失败：身份验证未通过')
              : this.t('Tắt máy thất bại: Sai thông tin xác thực', 'Shutdown failed: Unauthorized', '关机失败：身份验证未通过')
        );
      } else {
        this.showToast(
          action === 'unlock'
            ? this.t(`Đăng nhập thất bại (mã ${lastResponse.responseCode})`, `Login failed (code ${lastResponse.responseCode})`, `登录失败 (状态码 ${lastResponse.responseCode})`)
            : action === 'lock'
              ? this.t(`Khóa thất bại (mã ${lastResponse.responseCode})`, `Lock failed (code ${lastResponse.responseCode})`, `锁屏失败 (状态码 ${lastResponse.responseCode})`)
              : this.t(`Tắt máy thất bại (mã ${lastResponse.responseCode})`, `Shutdown failed (code ${lastResponse.responseCode})`, `关机失败 (状态码 ${lastResponse.responseCode})`)
        );
      }
    } finally {
      if (this.waitTimerId !== -1) {
        clearInterval(this.waitTimerId);
        this.waitTimerId = -1;
      }
      this.isWaitingForPc = false;
      this.isBusy = false;
    }
  }

  private switchTab(tab: 'scan' | 'storage' | 'unlock' | 'settings'): void {
    this.getUIContext().animateTo({ duration: 240, curve: Curve.FastOutSlowIn }, () => {
      this.activeTab = tab;
      this.showDrawer = false;
    });
  }

  private openDrawer(): void {
    this.getUIContext().animateTo({ duration: 260, curve: Curve.FastOutSlowIn }, () => {
      this.showDrawer = true;
    });
  }

  private closeDrawer(): void {
    this.getUIContext().animateTo({ duration: 220, curve: Curve.FastOutSlowIn }, () => {
      this.showDrawer = false;
    });
  }

  private async pickBackgroundImage(): Promise<void> {
    try {
      const options = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = 1;
      const picker = new photoAccessHelper.PhotoViewPicker();
      const res = await picker.select(options);
      if (res && res.photoUris && res.photoUris.length > 0) {
        this.customBgUri = res.photoUris[0];
        this.themeStyle = 'custom';
        await this.saveState();
        this.showToast(this.t('Đã đổi hình nền ảnh!', 'Background photo updated!', '已更换背景图片！'));
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, `PhotoViewPicker failed: ${JSON.stringify(err)}`);
      this.showToast(this.t('Không chọn được ảnh', 'Failed to pick photo', '选择图片失败'));
    }
  }

  private async openTailscaleApp(): Promise<void> {
    const candidates: string[] = [
      'io.github.tailscaleohos',
      'io.github.rockymtnwolf.mesharc',
      'io.github.rockymtnwolf.tunnelark'
    ];
    const context = getContext(this) as common.UIAbilityContext;

    for (let i = 0; i < candidates.length; i++) {
      try {
        await context.startAbility({
          bundleName: candidates[i],
          abilityName: 'EntryAbility'
        });
        return;
      } catch (err) {
        hilog.warn(DOMAIN, TAG, `startAbility ${candidates[i]} failed: ${JSON.stringify(err)}`);
      }
    }
    this.showToast(this.t('Chưa mở được MeshArc trên máy', 'MeshArc app not found', '未在设备上找到 MeshArc'));
  }

  private getTabTitle(): string {
    if (this.activeTab === 'unlock') {
      return this.t('1. Mở máy & Tắt máy', '1. Unlock & Power', '1. 解锁与关机');
    }
    if (this.activeTab === 'storage') {
      return this.t('2. Lưu trữ & Tài khoản', '2. Saved PCs', '2. 已保存电脑');
    }
    if (this.activeTab === 'scan') {
      return this.t('3. Quét thiết bị', '3. Scan Devices', '3. 扫描设备');
    }
    return this.t('4. Cài đặt', '4. Settings', '4. 设置');
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // Nen anh tu chon tu thu vien (neu co) + lop phu toi nhe giu chu ro net
      if (this.themeStyle === 'custom' && this.customBgUri.length > 0) {
        Image(this.customBgUri)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .hitTestBehavior(HitTestMode.None)

        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#55000000')
          .hitTestBehavior(HitTestMode.None)
      }

      // Nen hinh dau van tay lon o giua man hinh
      Column() {
        SymbolGlyph($r('sys.symbol.touchid'))
          .fontSize(340)
          .fontColor([this.getWatermarkColor()])
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .hitTestBehavior(HitTestMode.None)

      Column() {
        // Top Header Bar
        Row({ space: 12 }) {
          Button('☰')
            .width(40)
            .height(40)
            .fontSize(20)
            .fontColor(this.textPrimary())
            .backgroundColor(this.bgSubBtn())
            .borderRadius(20)
            .padding(0)
            .onClick(() => {
              this.openDrawer();
            })

          Column({ space: 2 }) {
            Text('Remote Unlock')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.textPrimary())
            Text(this.getTabTitle())
              .fontSize(12)
              .fontColor(this.accentColor())
              .fontWeight(FontWeight.Medium)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Button('MeshArc')
            .width(92)
            .height(36)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor('#0A59F7')
            .borderRadius(18)
            .onClick(() => {
              this.openTailscaleApp();
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 10 })

        // ================= PHAN 1: MO MAY & TAT MAY (VUOT TOAN MAN HINH) =================
        if (this.activeTab === 'unlock') {
          Column({ space: 12 }) {
            Row({ space: 10 }) {
              Column({ space: 4 }) {
                Text(this.t('ĐANG CHỌN', 'SELECTED TARGET', '当前选中'))
                  .fontSize(11)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.accentColor())
                  .width('100%')

                if (this.getSelectedPc()) {
                  Text(this.getSelectedPc()!.name)
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.textPrimary())
                    .width('100%')

                  Text(
                    this.getSelectedAccount(this.getSelectedPc())
                      ? `👤 ${this.getSelectedAccount(this.getSelectedPc())!.username}`
                      : this.t('Chưa có tài khoản (bấm để thêm)', 'No account (tap to add)', '暂无账户（点击添加）')
                  )
                    .fontSize(13)
                    .fontColor(this.getSelectedAccount(this.getSelectedPc()) ? this.textSecondary() : '#FF6B57')
                    .width('100%')
                } else {
                  Text(this.t('Chưa chọn PC nào (bấm để quét/chọn)', 'No PC selected (tap to scan/select)', '尚未选择电脑（点击扫描/选择）'))
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#FF6B57')
                    .width('100%')
                }
              }
              .layoutWeight(1)
              .padding(14)
              .backgroundColor(this.bgCard())
              .borderRadius(16)
              .onClick(() => {
                this.activeTab = this.savedPcs.length > 0 ? 'storage' : 'scan';
              })

              Button(this.t('Khóa', 'Lock', '锁屏'))
                .width(92)
                .height(82)
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFFFFF')
                .backgroundColor('#E88526')
                .borderRadius(16)
                .enabled(!this.isBusy && !this.isScanning)
                .onClick(() => {
                  this.startFingerprintAuth('lock');
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            // Vung vuot toan man hinh con lai
            Stack({ alignContent: Alignment.BottomEnd }) {
              Column() {
                Text(this.t('Vuốt lên để Mở khóa Windows', 'Swipe up to Unlock Windows', '向上滑动以解锁 Windows'))
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.accentColor())
                  .margin({ top: 20 })

                Blank()

                Column({ space: 6 }) {
                  SymbolGlyph($r('sys.symbol.touchid'))
                    .fontSize(64)
                    .fontColor([this.countdownAction !== null || this.swipeOffsetY > 10 ? '#FF6B57' : this.accentColor()])
                  Text(
                    this.countdownAction === 'shutdown'
                      ? this.t(`Sẽ tắt máy sau ${this.countdownSec}s...`, `Shutting down in ${this.countdownSec}s...`, `${this.countdownSec} 秒后将关闭电脑...`)
                      : this.countdownAction === 'lock'
                        ? this.t(`Sẽ khóa máy sau ${this.countdownSec}s...`, `Locking PC in ${this.countdownSec}s...`, `${this.countdownSec} 秒后将锁定电脑...`)
                        : this.isWaitingForPc
                          ? this.t(`Đang đợi máy tính bật... (${this.waitRemainingSec}s)`, `Waiting for PC... (${this.waitRemainingSec}s)`, `正在等待电脑启动... (${this.waitRemainingSec}s)`)
                          : this.swipeOffsetY < -15
                            ? this.t('Thả tay để Mở khóa', 'Release to Unlock', '松手即可解锁')
                            : this.swipeOffsetY > 15
                              ? this.t('Thả tay để Tắt máy', 'Release to Shutdown', '松手即可关机')
                              : this.t('Vuốt lên / xuống tại đây', 'Swipe up or down here', '在此处上下滑动')
                  )
                    .fontSize(13)
                    .fontWeight(this.isWaitingForPc || this.countdownAction !== null ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(
                      this.countdownAction !== null
                        ? '#FF6B57'
                        : this.isWaitingForPc
                          ? this.accentColor()
                          : this.textSecondary()
                    )
                }
                .translate({ y: this.swipeOffsetY })
                .opacity(this.getSwipeOpacity())
                .scale({
                  x: this.hideSwipeCenter ? 0.75 : Math.max(0.8, 1 - Math.abs(this.swipeOffsetY) / 300),
                  y: this.hideSwipeCenter ? 0.75 : Math.max(0.8, 1 - Math.abs(this.swipeOffsetY) / 300)
                })

                Blank()

                Text(this.t('Vuốt xuống để Tắt máy (Shutdown)', 'Swipe down to Shutdown', '向下滑动以关闭电脑'))
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FF6B57')
                  .margin({ bottom: 20 })
              }
              .width('100%')
              .height('100%')
              .enabled(!this.isBusy && !this.isScanning)
              .gesture(
                PanGesture({ direction: PanDirection.Vertical })
                  .onActionUpdate((event: GestureEvent) => {
                    this.swipeOffsetY = Math.max(-75, Math.min(75, event.offsetY));
                  })
                  .onActionEnd(() => {
                    const dy = this.swipeOffsetY;
                    if (dy <= -40) {
                      this.hideSwipeCenter = true;
                      this.swipeOffsetY = 0;
                      this.startFingerprintAuth('unlock');
                    } else if (dy >= 40) {
                      this.hideSwipeCenter = true;
                      this.swipeOffsetY = 0;
                      this.startFingerprintAuth('shutdown');
                    } else {
                      this.restoreSwipeCenter();
                    }
                  })
                  .onActionCancel(() => {
                    this.restoreSwipeCenter();
                  })
              )

              if (this.isWaitingForPc || this.countdownAction !== null) {
                Button('✕')
                  .width(48)
                  .height(48)
                  .fontSize(20)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                  .backgroundColor('#E84026')
                  .borderRadius(24)
                  .padding(0)
                  .margin({ bottom: 14, right: 14 })
                  .transition(
                    TransitionEffect.OPACITY
                      .combine(TransitionEffect.scale({ x: 0.8, y: 0.8 }))
                      .animation({ duration: 200, curve: Curve.FastOutSlowIn })
                  )
                  .onClick(() => {
                    this.cancelWaitingForPc();
                  })
              }
            }
            .width('100%')
            .layoutWeight(1)
            .backgroundColor(this.isLight() ? '#66F5F7FA' : '#40000000')
            .borderRadius(28)
            .border({ width: 1, color: this.isLight() ? '#220A59F7' : '#33FFFFFF' })

            // Chon che do xac thuc o cuoi
            Row({ space: 8 }) {
              Button(this.t('Tự động', 'Auto', '自动'))
                .layoutWeight(1)
                .height(38)
                .fontSize(13)
                .fontColor(this.authMode === 'both' ? '#FFFFFF' : this.textPrimary())
                .backgroundColor(this.authMode === 'both' ? '#0A59F7' : this.bgSubBtn())
                .borderRadius(19)
                .onClick(() => { this.authMode = 'both'; })

              Button(this.t('Vân tay', 'Fingerprint', '指纹'))
                .layoutWeight(1)
                .height(38)
                .fontSize(13)
                .fontColor(this.authMode === 'fingerprint' ? '#FFFFFF' : this.textPrimary())
                .backgroundColor(this.authMode === 'fingerprint' ? '#0A59F7' : this.bgSubBtn())
                .borderRadius(19)
                .onClick(() => { this.authMode = 'fingerprint'; })

              Button(this.t('Khuôn mặt', 'Face ID', '人脸'))
                .layoutWeight(1)
                .height(38)
                .fontSize(13)
                .fontColor(this.authMode === 'face' ? '#FFFFFF' : this.textPrimary())
                .backgroundColor(this.authMode === 'face' ? '#0A59F7' : this.bgSubBtn())
                .borderRadius(19)
                .onClick(() => { this.authMode = 'face'; })
            }
            .width('100%')
          }
          .layoutWeight(1)
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 16 })
        } else {
          Scroll() {
            Column({ space: 14 }) {
              // ================= PHAN 2: LUU TRU & THEM TAI KHOAN =================
              if (this.activeTab === 'storage') {
                if (this.savedPcs.length === 0) {
                  Column({ space: 10 }) {
                    Text(this.t('Chưa có PC nào trong lưu trữ', 'No saved PCs yet', '暂无已保存的电脑'))
                      .fontSize(15)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.textPrimary())
                    Button(this.t('Đi tới Quét thiết bị', 'Go to Scan Devices', '前往扫描设备'))
                      .height(40)
                      .fontColor('#FFFFFF')
                      .backgroundColor('#0A59F7')
                      .borderRadius(20)
                      .onClick(() => {
                        this.activeTab = 'scan';
                      })
                  }
                  .width('100%')
                  .padding(24)
                  .backgroundColor(this.bgCard())
                  .borderRadius(16)
                } else {
                  ForEach(this.savedPcs, (pc: SavedPc) => {
                    Column({ space: 8 }) {
                      Row() {
                        Column({ space: 2 }) {
                          Text(pc.name)
                            .fontSize(16)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(this.textPrimary())
                          Text(
                            pc.connMode === 'bluetooth'
                              ? `Bluetooth • ${pc.btAddress}`
                              : `${pc.connMode === 'wifi' ? 'Wi-Fi' : this.t('Thủ công', 'Manual', '手动')} • ${pc.ip}:${pc.port}`
                          )
                            .fontSize(12)
                            .fontColor(this.textSecondary())
                        }
                        .layoutWeight(1)
                        .alignItems(HorizontalAlign.Start)
                        .onClick(() => {
                          this.selectedPcId = pc.id;
                          if (pc.accounts.length > 0 && !pc.accounts.some((a: SavedAccount) => a.id === this.selectedAccountId)) {
                            this.selectedAccountId = pc.accounts[0].id;
                          }
                          this.saveState();
                        })

                        Button('⋮')
                          .width(34)
                          .height(34)
                          .fontSize(18)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(this.textPrimary())
                          .backgroundColor(this.bgInput())
                          .borderRadius(17)
                          .padding(0)
                          .bindMenu([
                            {
                              value: this.t('Thêm tài khoản Windows', 'Add Windows Account', '添加 Windows 账户'),
                              action: () => {
                                this.addAccountForPcId = pc.id;
                                this.newUsername = '';
                                this.newPassword = '';
                              }
                            },
                            {
                              value: this.t('Xóa PC này', 'Delete this PC', '删除此电脑'),
                              action: () => {
                                this.removePc(pc.id);
                              }
                            }
                          ])
                      }
                      .width('100%')

                      if (pc.accounts.length === 0) {
                        Text(this.t('Chưa có tài khoản — bấm ⋮ để thêm tài khoản', 'No account — tap ⋮ to add account', '暂无账户 — 点击 ⋮ 添加账户'))
                          .fontSize(12)
                          .fontColor('#FF6B57')
                          .width('100%')
                      } else {
                        Flex({ wrap: FlexWrap.Wrap }) {
                          ForEach(pc.accounts, (acc: SavedAccount) => {
                            Row({ space: 6 }) {
                              Text(`👤 ${acc.username}`)
                                .fontSize(13)
                                .fontColor(this.selectedPcId === pc.id && this.getSelectedAccount(pc)?.id === acc.id ? '#FFFFFF' : this.textPrimary())
                                .onClick(() => {
                                  this.selectedPcId = pc.id;
                                  this.selectedAccountId = acc.id;
                                  this.saveState();
                                })

                              Text('✕')
                                .fontSize(12)
                                .fontColor(this.selectedPcId === pc.id && this.getSelectedAccount(pc)?.id === acc.id ? '#FFD6D6' : this.textSecondary())
                                .onClick(() => {
                                  this.removeAccount(pc.id, acc.id);
                                })
                            }
                            .padding({ left: 12, right: 10, top: 6, bottom: 6 })
                            .backgroundColor(this.selectedPcId === pc.id && this.getSelectedAccount(pc)?.id === acc.id ? '#0A59F7' : this.bgInput())
                            .borderRadius(16)
                            .margin({ right: 6, top: 4 })
                          })
                        }
                        .width('100%')
                      }
                    }
                    .width('100%')
                    .padding(14)
                    .backgroundColor(this.selectedPcId === pc.id ? this.bgCardSelected() : this.bgCard())
                    .borderRadius(16)
                    .border({
                      width: this.selectedPcId === pc.id ? 1.5 : 0,
                      color: this.accentColor()
                    })
                  })

                  Button(this.t('Chuyển sang Mở khóa máy →', 'Go to Unlock →', '前往解锁电脑 →'))
                    .width('100%')
                    .height(44)
                    .fontColor('#FFFFFF')
                    .backgroundColor('#0A59F7')
                    .borderRadius(22)
                    .onClick(() => {
                      this.activeTab = 'unlock';
                    })
                }
              }

              // ================= PHAN 3: QUET THIET BI =================
              if (this.activeTab === 'scan') {
                Column({ space: 12 }) {
                  Text(this.t('CHỌN KIỂU QUÉT / THÊM PC', 'SELECT SCAN / ADD METHOD', '选择扫描 / 添加方式'))
                    .fontSize(12)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.accentColor())
                    .width('100%')

                  Row({ space: 6 }) {
                    Button('Wi-Fi')
                      .layoutWeight(1)
                      .height(36)
                      .fontSize(13)
                      .fontColor(this.scanMode === 'wifi' ? '#FFFFFF' : this.textPrimary())
                      .backgroundColor(this.scanMode === 'wifi' ? '#0A59F7' : this.bgInput())
                      .borderRadius(18)
                      .onClick(() => { this.scanMode = 'wifi'; })

                    Button('Bluetooth')
                      .layoutWeight(1)
                      .height(36)
                      .fontSize(13)
                      .fontColor(this.scanMode === 'bluetooth' ? '#FFFFFF' : this.textPrimary())
                      .backgroundColor(this.scanMode === 'bluetooth' ? '#0A59F7' : this.bgInput())
                      .borderRadius(18)
                      .onClick(() => { this.scanMode = 'bluetooth'; })

                    Button(this.t('Thủ công', 'Manual', '手动'))
                      .layoutWeight(1)
                      .height(36)
                      .fontSize(13)
                      .fontColor(this.scanMode === 'manual' ? '#FFFFFF' : this.textPrimary())
                      .backgroundColor(this.scanMode === 'manual' ? '#0A59F7' : this.bgInput())
                      .borderRadius(18)
                      .onClick(() => { this.scanMode = 'manual'; })
                  }
                  .width('100%')

                  if (this.scanMode === 'wifi') {
                    Row({ space: 8 }) {
                      TextInput({ text: this.pcPort, placeholder: 'Port (2091)' })
                        .type(InputType.Number)
                        .fontColor(this.textPrimary())
                        .placeholderColor(this.textPlaceholder())
                        .backgroundColor(this.bgInput())
                        .borderRadius(10)
                        .layoutWeight(1)
                        .onChange((val: string) => { this.pcPort = val; })

                      Button(this.isScanning ? this.scanProgress : this.t('Quét tìm PC', 'Scan PC', '扫描电脑'))
                        .layoutWeight(2)
                        .height(42)
                        .fontSize(14)
                        .fontColor('#FFFFFF')
                        .backgroundColor('#0A59F7')
                        .borderRadius(10)
                        .enabled(!this.isScanning)
                        .onClick(() => {
                          this.scanForLaptop();
                        })
                    }
                    .width('100%')

                    if (this.foundIps.length > 0) {
                      Text(this.t('Chạm vào PC tìm thấy để lưu:', 'Tap a PC to save:', '点击发现的电脑进行保存：'))
                        .fontSize(12)
                        .fontColor(this.textSecondary())
                        .width('100%')
                      Flex({ wrap: FlexWrap.Wrap }) {
                        ForEach(this.foundIps, (ip: string) => {
                          Button(`+ ${ip}`)
                            .height(34)
                            .fontSize(13)
                            .fontColor(this.textPrimary())
                            .backgroundColor(this.bgInput())
                            .borderRadius(17)
                            .margin({ right: 6, top: 4 })
                            .onClick(() => {
                              this.addAndSelectPc(`PC (${ip})`, 'wifi', ip, this.pcPort, '');
                            })
                        })
                      }
                      .width('100%')
                    }
                  }

                  if (this.scanMode === 'bluetooth') {
                    Button(this.isScanning ? this.t('Đang quét...', 'Scanning...', '扫描中...') : this.t('Quét Bluetooth đã ghép nối', 'Scan paired Bluetooth', '扫描已配对蓝牙'))
                      .width('100%')
                      .height(42)
                      .fontSize(14)
                      .fontColor('#FFFFFF')
                      .backgroundColor('#0A59F7')
                      .borderRadius(10)
                      .enabled(!this.isScanning)
                      .onClick(() => {
                        this.scanBluetoothPaired();
                      })

                    if (this.btDevices.length > 0) {
                      Text(this.t('Chạm vào thiết bị để lưu:', 'Tap a device to save:', '点击设备保存：'))
                        .fontSize(12)
                        .fontColor(this.textSecondary())
                        .width('100%')
                      Flex({ wrap: FlexWrap.Wrap }) {
                        ForEach(this.btDevices, (dev: BtDeviceItem) => {
                          Button(`+ ${dev.name}`)
                            .height(34)
                            .fontSize(13)
                            .fontColor(this.textPrimary())
                            .backgroundColor(this.bgInput())
                            .borderRadius(17)
                            .margin({ right: 6, top: 4 })
                            .onClick(() => {
                              this.addAndSelectPc(dev.name, 'bluetooth', '', '2091', dev.address);
                            })
                        })
                      }
                      .width('100%')
                    }

                    Row({ space: 8 }) {
                      TextInput({ text: this.btAddress, placeholder: this.t('Hoặc nhập MAC (AA:BB:...)', 'Or MAC (AA:BB:...)', '或输入 MAC 地址') })
                        .fontColor(this.textPrimary())
                        .placeholderColor(this.textPlaceholder())
                        .backgroundColor(this.bgInput())
                        .borderRadius(10)
                        .layoutWeight(2)
                        .onChange((val: string) => { this.btAddress = val; })

                      Button(this.t('Lưu', 'Save', '保存'))
                        .layoutWeight(1)
                        .height(42)
                        .fontColor('#FFFFFF')
                        .backgroundColor('#0A59F7')
                        .borderRadius(10)
                        .onClick(() => {
                          if (this.btAddress.trim()) {
                            this.addAndSelectPc(`BT (${this.btAddress.trim()})`, 'bluetooth', '', '2091', this.btAddress);
                          }
                        })
                    }
                    .width('100%')
                  }

                  if (this.scanMode === 'manual') {
                    TextInput({ text: this.manualName, placeholder: this.t('Tên gợi nhớ (vd: Laptop Nhà)', 'PC Name (e.g. My Laptop)', '电脑备注名称') })
                      .fontColor(this.textPrimary())
                      .placeholderColor(this.textPlaceholder())
                      .backgroundColor(this.bgInput())
                      .borderRadius(10)
                      .onChange((val: string) => { this.manualName = val; })

                    Row({ space: 8 }) {
                      TextInput({ text: this.pcIp, placeholder: 'IP (192.168.1.x / 100.x.x.x)' })
                        .fontColor(this.textPrimary())
                        .placeholderColor(this.textPlaceholder())
                        .backgroundColor(this.bgInput())
                        .borderRadius(10)
                        .layoutWeight(3)
                        .onChange((val: string) => { this.pcIp = val; })

                      TextInput({ text: this.pcPort, placeholder: '2091' })
                        .type(InputType.Number)
                        .fontColor(this.textPrimary())
                        .placeholderColor(this.textPlaceholder())
                        .backgroundColor(this.bgInput())
                        .borderRadius(10)
                        .layoutWeight(1)
                        .onChange((val: string) => { this.pcPort = val; })
                    }
                    .width('100%')

                    Button(this.t('Lưu PC này', 'Save this PC', '保存此电脑'))
                      .width('100%')
                      .height(42)
                      .fontColor('#FFFFFF')
                      .backgroundColor('#0A59F7')
                      .borderRadius(10)
                      .onClick(() => {
                        if (!this.pcIp.trim()) {
                          this.showToast(this.t('Vui lòng nhập IP!', 'Please enter IP!', '请输入 IP 地址！'));
                          return;
                        }
                        const pcLabel = this.manualName.trim() ? this.manualName.trim() : `PC (${this.pcIp.trim()})`;
                        this.addAndSelectPc(pcLabel, 'manual', this.pcIp, this.pcPort, '');
                        this.manualName = '';
                      })
                  }
                }
                .width('100%')
                .padding(16)
                .backgroundColor(this.bgCard())
                .borderRadius(16)
              }

              // ================= PHAN 4: CAI DAT =================
              if (this.activeTab === 'settings') {
                Column({ space: 14 }) {
                  Text(this.t('Hình nền & Giao diện', 'Theme & Background', '主题与背景'))
                    .fontSize(13)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.textSecondary())
                    .width('100%')

                  Flex({ wrap: FlexWrap.Wrap }) {
                    Button(this.t('Sáng', 'Light', '浅白'))
                      .height(38)
                      .fontSize(13)
                      .fontColor(this.themeStyle === 'light' ? '#FFFFFF' : this.textPrimary())
                      .backgroundColor(this.themeStyle === 'light' ? '#0A59F7' : this.bgInput())
                      .borderRadius(19)
                      .margin({ right: 8, top: 6 })
                      .onClick(() => { this.themeStyle = 'light'; this.saveState(); })

                    Button(this.t('Đen tối', 'Dark', '纯黑'))
                      .height(38)
                      .fontSize(13)
                      .fontColor(this.themeStyle === 'dark' ? '#FFFFFF' : this.textPrimary())
                      .backgroundColor(this.themeStyle === 'dark' ? '#0A59F7' : this.bgInput())
                      .borderRadius(19)
                      .margin({ right: 8, top: 6 })
                      .onClick(() => { this.themeStyle = 'dark'; this.saveState(); })

                    Button(this.t('Đại dương', 'Ocean', '深海蓝'))
                      .height(38)
                      .fontSize(13)
                      .fontColor(this.themeStyle === 'ocean' ? '#FFFFFF' : this.textPrimary())
                      .backgroundColor(this.themeStyle === 'ocean' ? '#0A59F7' : this.bgInput())
                      .borderRadius(19)
                      .margin({ right: 8, top: 6 })
                      .onClick(() => { this.themeStyle = 'ocean'; this.saveState(); })

                    Button(this.t('Cực quang', 'Aurora', '极光紫'))
                      .height(38)
                      .fontSize(13)
                      .fontColor(this.themeStyle === 'aurora' ? '#FFFFFF' : this.textPrimary())
                      .backgroundColor(this.themeStyle === 'aurora' ? '#0A59F7' : this.bgInput())
                      .borderRadius(19)
                      .margin({ right: 8, top: 6 })
                      .onClick(() => { this.themeStyle = 'aurora'; this.saveState(); })

                    Button(this.t('Hoàng hôn', 'Sunset', '落日红'))
                      .height(38)
                      .fontSize(13)
                      .fontColor(this.themeStyle === 'sunset' ? '#FFFFFF' : this.textPrimary())
                      .backgroundColor(this.themeStyle === 'sunset' ? '#0A59F7' : this.bgInput())
                      .borderRadius(19)
                      .margin({ right: 8, top: 6 })
                      .onClick(() => { this.themeStyle = 'sunset'; this.saveState(); })

                    Button(this.t('Chọn ảnh từ máy', 'Pick Photo', '选择相册图片'))
                      .height(38)
                      .fontSize(13)
                      .fontColor(this.themeStyle === 'custom' ? '#FFFFFF' : this.textPrimary())
                      .backgroundColor(this.themeStyle === 'custom' ? '#0A59F7' : this.bgInput())
                      .borderRadius(19)
                      .margin({ right: 8, top: 6 })
                      .onClick(() => { this.pickBackgroundImage(); })
                  }
                  .width('100%')

                  Text(this.t('Ngôn ngữ (Language)', 'Language', '语言设置'))
                    .fontSize(13)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.textSecondary())
                    .width('100%')

                  Row({ space: 8 }) {
                    Button('Tiếng Việt')
                      .layoutWeight(1)
                      .height(40)
                      .fontSize(12)
                      .fontColor(this.lang === 'vi' ? '#FFFFFF' : this.textPrimary())
                      .backgroundColor(this.lang === 'vi' ? '#0A59F7' : this.bgInput())
                      .borderRadius(20)
                      .onClick(() => { this.lang = 'vi'; this.saveState(); })

                    Button('English')
                      .layoutWeight(1)
                      .height(40)
                      .fontSize(12)
                      .fontColor(this.lang === 'en' ? '#FFFFFF' : this.textPrimary())
                      .backgroundColor(this.lang === 'en' ? '#0A59F7' : this.bgInput())
                      .borderRadius(20)
                      .onClick(() => { this.lang = 'en'; this.saveState(); })

                    Button('中文')
                      .layoutWeight(1)
                      .height(40)
                      .fontSize(12)
                      .fontColor(this.lang === 'zh' ? '#FFFFFF' : this.textPrimary())
                      .backgroundColor(this.lang === 'zh' ? '#0A59F7' : this.bgInput())
                      .borderRadius(20)
                      .onClick(() => { this.lang = 'zh'; this.saveState(); })
                  }
                  .width('100%')

                  Row() {
                    Column({ space: 2 }) {
                      Text(this.t('Tự động mở khóa khi mở app', 'Auto-unlock on launch', '启动应用时自动解锁'))
                        .fontSize(14)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.textPrimary())
                      Text(this.t('Vừa mở app sẽ tự quét Face/Vân tay luôn', 'Automatically scan Face/Fingerprint on startup', '打开应用后自动调起人脸/指纹验证'))
                        .fontSize(11)
                        .fontColor(this.textSecondary())
                    }
                    .layoutWeight(1)
                    .alignItems(HorizontalAlign.Start)

                    Toggle({ type: ToggleType.Switch, isOn: this.autoUnlockOnLaunch })
                      .selectedColor('#0A59F7')
                      .onChange((isOn: boolean) => {
                        this.autoUnlockOnLaunch = isOn;
                        this.saveState();
                      })
                  }
                  .width('100%')
                  .padding({ top: 6 })
                }
                .width('100%')
                .padding(16)
                .backgroundColor(this.bgCard())
                .borderRadius(16)
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, bottom: 24 })
          }
          .layoutWeight(1)
          .width('100%')
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)

      // ================= MENU 3 GACH (SIDE DRAWER) =================
      if (this.showDrawer) {
        Row() {
          Column({ space: 10 }) {
            Row() {
              Text('Menu')
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.textPrimary())
                .layoutWeight(1)

              Text('✕')
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.textSecondary())
                .padding(4)
                .onClick(() => {
                  this.closeDrawer();
                })
            }
            .width('100%')
            .margin({ top: 16, bottom: 10 })

            Button(this.t('1. Mở máy & Tắt máy', '1. Unlock & Power', '1. 解锁与关机'))
              .width('100%')
              .height(44)
              .fontSize(14)
              .fontColor(this.activeTab === 'unlock' ? '#FFFFFF' : this.textPrimary())
              .backgroundColor(this.activeTab === 'unlock' ? '#0A59F7' : this.bgSubBtn())
              .borderRadius(12)
              .onClick(() => {
                this.switchTab('unlock');
              })

            Button(this.t('2. Lưu trữ & Tài khoản', '2. Saved PCs', '2. 已保存电脑'))
              .width('100%')
              .height(44)
              .fontSize(14)
              .fontColor(this.activeTab === 'storage' ? '#FFFFFF' : this.textPrimary())
              .backgroundColor(this.activeTab === 'storage' ? '#0A59F7' : this.bgSubBtn())
              .borderRadius(12)
              .onClick(() => {
                this.switchTab('storage');
              })

            Button(this.t('3. Quét thiết bị', '3. Scan Devices', '3. 扫描设备'))
              .width('100%')
              .height(44)
              .fontSize(14)
              .fontColor(this.activeTab === 'scan' ? '#FFFFFF' : this.textPrimary())
              .backgroundColor(this.activeTab === 'scan' ? '#0A59F7' : this.bgSubBtn())
              .borderRadius(12)
              .onClick(() => {
                this.switchTab('scan');
              })

            Button(this.t('4. Cài đặt', '4. Settings', '4. 设置'))
              .width('100%')
              .height(44)
              .fontSize(14)
              .fontColor(this.activeTab === 'settings' ? '#FFFFFF' : this.textPrimary())
              .backgroundColor(this.activeTab === 'settings' ? '#0A59F7' : this.bgSubBtn())
              .borderRadius(12)
              .onClick(() => {
                this.switchTab('settings');
              })
          }
          .width('72%')
          .height('100%')
          .padding(18)
          .backgroundColor(this.bgModal())
          .transition(
            TransitionEffect.OPACITY
              .combine(TransitionEffect.translate({ x: -280 }))
              .animation({ duration: 260, curve: Curve.FastOutSlowIn })
          )

          Column()
            .layoutWeight(1)
            .height('100%')
            .backgroundColor('#80000000')
            .transition(TransitionEffect.OPACITY.animation({ duration: 220 }))
            .onClick(() => {
              this.closeDrawer();
            })
        }
        .width('100%')
        .height('100%')
      }

      // ================= POPUP THEM TAI KHOAN =================
      if (this.addAccountForPcId !== null) {
        Column() {
          Column({ space: 12 }) {
            Text(this.t('Thêm tài khoản Windows', 'Add Windows Account', '添加 Windows 账户'))
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.textPrimary())

            TextInput({ text: this.newUsername, placeholder: this.t('Tên user Windows (vd: ben35)', 'Windows username', 'Windows 用户名') })
              .fontColor(this.textPrimary())
              .placeholderColor(this.textPlaceholder())
              .backgroundColor(this.bgInput())
              .borderRadius(10)
              .onChange((val: string) => { this.newUsername = val; })

            Stack({ alignContent: Alignment.End }) {
              TextInput({ text: this.newPassword, placeholder: this.t('Mật khẩu Windows (không phải PIN)', 'Windows password (not PIN)', 'Windows 密码（非 PIN 码）') })
                .type(this.showNewPassword ? InputType.Normal : InputType.Password)
                .showPasswordIcon(false)
                .padding({ right: 44 })
                .fontColor(this.textPrimary())
                .placeholderColor(this.textPlaceholder())
                .backgroundColor(this.bgInput())
                .borderRadius(10)
                .onChange((val: string) => { this.newPassword = val; })

              SymbolGlyph(this.showNewPassword ? $r('sys.symbol.eye') : $r('sys.symbol.eye_slash'))
                .fontSize(20)
                .fontColor([this.textPrimary()])
                .margin({ right: 14 })
                .onClick(() => {
                  this.showNewPassword = !this.showNewPassword;
                })
            }
            .width('100%')

            Row({ space: 10 }) {
              Button(this.t('Hủy', 'Cancel', '取消'))
                .layoutWeight(1)
                .height(42)
                .fontColor(this.textPrimary())
                .backgroundColor(this.bgSubBtn())
                .borderRadius(21)
                .onClick(() => {
                  this.addAccountForPcId = null;
                })

              Button(this.t('Lưu tài khoản', 'Save Account', '保存账户'))
                .layoutWeight(1)
                .height(42)
                .fontColor('#FFFFFF')
                .backgroundColor('#0A59F7')
                .borderRadius(21)
                .onClick(() => {
                  this.saveNewAccount();
                })
            }
            .width('100%')
          }
          .width('86%')
          .padding(20)
          .backgroundColor(this.bgModal())
          .borderRadius(20)
          .transition(
            TransitionEffect.OPACITY
              .combine(TransitionEffect.scale({ x: 0.92, y: 0.92 }))
              .animation({ duration: 220, curve: Curve.FastOutSlowIn })
          )
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
        .justifyContent(FlexAlign.Center)
        .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))
      }

      // ================= POPUP HOI VAN TAY KHI FACE 3D THAT BAI =================
      if (this.fallbackAction !== null) {
        Column() {
          Column({ space: 14 }) {
            Text(this.t('Quét khuôn mặt 3D thất bại', '3D Face scan failed', '3D 人脸验证失败'))
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.textPrimary())

            Text(this.t('Bạn muốn chuyển sang quét bằng vân tay hay kết thúc?', 'Switch to Fingerprint or cancel?', '是否改用指纹验证或取消？'))
              .fontSize(14)
              .fontColor(this.textSecondary())
              .textAlign(TextAlign.Center)

            Button(this.t('1. Quét bằng vân tay', '1. Scan Fingerprint', '1. 使用指纹验证'))
              .width('100%')
              .height(46)
              .fontSize(15)
              .fontColor('#FFFFFF')
              .backgroundColor('#0A59F7')
              .borderRadius(23)
              .onClick(() => {
                const act = this.fallbackAction;
                this.fallbackAction = null;
                if (act) {
                  setTimeout(() => {
                    this.runSingleAuth(act, userAuth.UserAuthType.FINGERPRINT, userAuth.AuthTrustLevel.ATL1, false);
                  }, 150);
                }
              })

            Button(this.t('2. Kết thúc', '2. Cancel', '2. 取消'))
              .width('100%')
              .height(44)
              .fontSize(15)
              .fontColor(this.textPrimary())
              .backgroundColor(this.bgSubBtn())
              .borderRadius(22)
              .onClick(() => {
                this.fallbackAction = null;
                this.restoreSwipeCenter();
                this.showToast(this.t('Đã kết thúc xác thực', 'Authentication canceled', '已取消验证'));
              })
          }
          .width('85%')
          .padding(20)
          .backgroundColor(this.bgModal())
          .borderRadius(20)
          .transition(
            TransitionEffect.OPACITY
              .combine(TransitionEffect.scale({ x: 0.92, y: 0.92 }))
              .animation({ duration: 220, curve: Curve.FastOutSlowIn })
          )
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
        .justifyContent(FlexAlign.Center)
        .transition(TransitionEffect.OPACITY.animation({ duration: 200 }))
      }
    }
    .width('100%')
    .height('100%')
    .linearGradient({
      direction: GradientDirection.Bottom,
      colors: this.getGradientColors()
    })
    .animation({ duration: 300, curve: Curve.FastOutSlowIn })
  }
}

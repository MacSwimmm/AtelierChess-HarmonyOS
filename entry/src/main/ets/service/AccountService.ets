/**
 * Atelier Chess 华为账号登录与本地身份持久化服务（HarmonyOS Account Kit）
 * - 使用官方 @kit.AccountKit（LoginWithHuaweiIDRequest）：个人开发者免费可用、免短信验证码、免输入密码
 * - 防 CSRF 校验 state、生成防重放 nonce、提取 UnionID / OpenID 建立稳定棋手身份
 * - 同时保留「游客试玩」兜底（适配无 HMS Core 的模拟器或尚未在 AGC 后台绑定证书指纹的调试阶段）
 */
import { authentication } from '@kit.AccountKit';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_DOMAIN = 0x3209;
const LOG_TAG = 'AtelierAccount';
const STORE_NAME = 'atelier_account_state';

export type AccountProviderType = 'none' | 'huawei' | 'guest';

export const KEY_ACCOUNT_SIGNED_IN = 'accountSignedIn';
export const KEY_ACCOUNT_PROVIDER = 'accountProvider';
export const KEY_ACCOUNT_USER_ID = 'accountUserId';
export const KEY_ACCOUNT_SHORT_TAG = 'accountShortTag';

export interface AccountSignInResult {
  ok: boolean;
  provider: AccountProviderType;
  userId: string;
  shortTag: string;
  errorMessage: string;
  errorCode?: number;
}

/**
 * 将长 OpenID / UnionID 折叠为 6 位易读大写棋手编号（用于界面展示，不暴露原始凭据）
 */
export function derivePlayerShortTag(rawId: string): string {
  let hash = 2166136261;
  for (let i = 0; i < rawId.length; i++) {
    hash ^= rawId.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  const unsigned = hash >>> 0;
  const alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  let out = '';
  let val = unsigned;
  for (let i = 0; i < 6; i++) {
    out += alphabet.charAt(val % alphabet.length);
    val = Math.floor(val / alphabet.length) + ((i + 3) * 17);
  }
  return out;
}

/**
 * 将 Account Kit 错误码映射为清晰可读的中文提示
 */
export function formatAccountKitError(code: number, fallbackMsg?: string): string {
  switch (code) {
    case 1001502012:
      return '已取消华为账号登录';
    case 1001502001:
      return '本机尚未登录华为账号，请先在系统「设置」登录华为账号，或先使用游客模式体验';
    case 1001500001:
      return '当前签名的证书指纹尚未在华为 AGC 后台登记（可先使用游客模式直接联机）';
    case 1001502002:
    case 1001502014:
      return '当前应用尚未在华为 AGC 后台开通华为账号登录服务（可先使用游客模式直接联机）';
    case 1001502005:
      return '华为账号服务网络连接异常，请检查网络后重试';
    case 1001500002:
      return '登录请求正在处理中，请稍候';
    case 12300001:
      return '当前设备环境暂不支持华为账号服务（如模拟器），可先使用游客模式联机';
    default:
      if (fallbackMsg && fallbackMsg.trim().length > 0) {
        return `华为账号登录失败 (${code})：${fallbackMsg}`;
      }
      return `华为账号登录失败（错误码 ${code}），可先使用游客模式联机`;
  }
}

class AccountService {
  private prefStore: preferences.Preferences | undefined = undefined;
  private initialized: boolean = false;

  init(context: common.UIAbilityContext): void {
    if (this.initialized) {
      return;
    }
    this.initialized = true;
    try {
      const store = preferences.getPreferencesSync(context, { name: STORE_NAME });
      this.prefStore = store;
      this.hydrateFromStore(store);
    } catch (_err) {
      this.writeDefaults();
      preferences.getPreferences(context, { name: STORE_NAME }).then((store: preferences.Preferences) => {
        this.prefStore = store;
        this.hydrateFromStore(store);
      }).catch(() => {});
    }
  }

  private writeDefaults(): void {
    AppStorage.setOrCreate<boolean>(KEY_ACCOUNT_SIGNED_IN, false);
    AppStorage.setOrCreate<AccountProviderType>(KEY_ACCOUNT_PROVIDER, 'none');
    AppStorage.setOrCreate<string>(KEY_ACCOUNT_USER_ID, '');
    AppStorage.setOrCreate<string>(KEY_ACCOUNT_SHORT_TAG, '');
  }

  private hydrateFromStore(store: preferences.Preferences): void {
    try {
      const rawProv = store.getSync(KEY_ACCOUNT_PROVIDER, 'none') as string;
      const provider: AccountProviderType = (rawProv === 'huawei' || rawProv === 'guest') ? rawProv : 'none';
      const userId = (store.getSync(KEY_ACCOUNT_USER_ID, '') as string).trim();
      const shortTag = (store.getSync(KEY_ACCOUNT_SHORT_TAG, '') as string).trim();
      const signedIn = provider !== 'none' && userId.length > 0;
      AppStorage.setOrCreate<boolean>(KEY_ACCOUNT_SIGNED_IN, signedIn);
      AppStorage.setOrCreate<AccountProviderType>(KEY_ACCOUNT_PROVIDER, signedIn ? provider : 'none');
      AppStorage.setOrCreate<string>(KEY_ACCOUNT_USER_ID, signedIn ? userId : '');
      AppStorage.setOrCreate<string>(KEY_ACCOUNT_SHORT_TAG, signedIn ? (shortTag || derivePlayerShortTag(userId)) : '');
    } catch (_err) {
      this.writeDefaults();
    }
  }

  isSignedIn(): boolean {
    return AppStorage.get<boolean>(KEY_ACCOUNT_SIGNED_IN) === true;
  }

  getProvider(): AccountProviderType {
    return AppStorage.get<AccountProviderType>(KEY_ACCOUNT_PROVIDER) ?? 'none';
  }

  getUserId(): string {
    return AppStorage.get<string>(KEY_ACCOUNT_USER_ID) ?? '';
  }

  getShortTag(): string {
    return AppStorage.get<string>(KEY_ACCOUNT_SHORT_TAG) ?? '';
  }

  /**
   * 调起鸿蒙系统级「华为账号登录」（免短信验证码、免填密码）
   */
  async signInWithHuaweiId(
    context: common.UIAbilityContext,
    forceLogin: boolean = true
  ): Promise<AccountSignInResult> {
    try {
      const provider = new authentication.HuaweiIDProvider();
      const loginRequest = provider.createLoginWithHuaweiIDRequest();
      loginRequest.forceLogin = forceLogin;
      loginRequest.idTokenSignAlgorithm = authentication.IdTokenSignAlgorithm.PS256;
      const stateToken = util.generateRandomUUID();
      loginRequest.state = stateToken;
      loginRequest.nonce = util.generateRandomUUID();

      const controller = new authentication.AuthenticationController(context);
      const response = await controller.executeRequest(loginRequest) as authentication.LoginWithHuaweiIDResponse;

      if (response.state !== undefined && response.state !== stateToken) {
        hilog.error(LOG_DOMAIN, LOG_TAG, 'Huawei ID login state mismatch');
        return {
          ok: false,
          provider: 'none',
          userId: '',
          shortTag: '',
          errorMessage: '安全校验（state）不一致，请重试'
        };
      }

      const credential = response.data;
      const rawIdentity = (credential?.unionID && credential.unionID.length > 0)
        ? credential.unionID
        : (credential?.openID ?? '');

      if (!rawIdentity) {
        return {
          ok: false,
          provider: 'none',
          userId: '',
          shortTag: '',
          errorMessage: '未获取到华为账号标识，请重试'
        };
      }

      const shortTag = derivePlayerShortTag(rawIdentity);
      const userId = `hw_${shortTag}`;
      this.saveAccountState('huawei', userId, shortTag);
      hilog.info(LOG_DOMAIN, LOG_TAG, 'Huawei ID sign-in success tag=%{public}s', shortTag);

      return {
        ok: true,
        provider: 'huawei',
        userId: userId,
        shortTag: shortTag,
        errorMessage: ''
      };
    } catch (err) {
      const bizErr = err as BusinessError;
      const code = bizErr?.code ?? -1;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'Huawei ID sign-in failed code=%{public}d msg=%{public}s',
        code, bizErr?.message ?? '');
      return {
        ok: false,
        provider: 'none',
        userId: '',
        shortTag: '',
        errorMessage: formatAccountKitError(code, bizErr?.message),
        errorCode: code
      };
    }
  }

  /**
   * 游客试玩登录（本地持久唯一 ID，适配模拟器或 AGC 未配置阶段）
   */
  signInAsGuest(): AccountSignInResult {
    const existing = this.getUserId();
    if (this.getProvider() === 'guest' && existing.length > 0) {
      const tag = this.getShortTag() || derivePlayerShortTag(existing);
      return {
        ok: true,
        provider: 'guest',
        userId: existing,
        shortTag: tag,
        errorMessage: ''
      };
    }
    const seed = `${util.generateRandomUUID()}_${Date.now()}`;
    const shortTag = derivePlayerShortTag(seed);
    const userId = `guest_${shortTag}`;
    this.saveAccountState('guest', userId, shortTag);
    hilog.info(LOG_DOMAIN, LOG_TAG, 'Guest sign-in ready tag=%{public}s', shortTag);
    return {
      ok: true,
      provider: 'guest',
      userId: userId,
      shortTag: shortTag,
      errorMessage: ''
    };
  }

  signOut(): void {
    this.saveAccountState('none', '', '');
    hilog.info(LOG_DOMAIN, LOG_TAG, 'Account signed out');
  }

  private saveAccountState(provider: AccountProviderType, userId: string, shortTag: string): void {
    const signedIn = provider !== 'none' && userId.length > 0;
    AppStorage.setOrCreate<boolean>(KEY_ACCOUNT_SIGNED_IN, signedIn);
    AppStorage.setOrCreate<AccountProviderType>(KEY_ACCOUNT_PROVIDER, signedIn ? provider : 'none');
    AppStorage.setOrCreate<string>(KEY_ACCOUNT_USER_ID, signedIn ? userId : '');
    AppStorage.setOrCreate<string>(KEY_ACCOUNT_SHORT_TAG, signedIn ? shortTag : '');

    if (!this.prefStore) {
      return;
    }
    try {
      this.prefStore.putSync(KEY_ACCOUNT_PROVIDER, signedIn ? provider : 'none');
      this.prefStore.putSync(KEY_ACCOUNT_USER_ID, signedIn ? userId : '');
      this.prefStore.putSync(KEY_ACCOUNT_SHORT_TAG, signedIn ? shortTag : '');
      this.prefStore.flush().catch(() => {});
    } catch (_err) {}
  }
}

export const accountService: AccountService = new AccountService();

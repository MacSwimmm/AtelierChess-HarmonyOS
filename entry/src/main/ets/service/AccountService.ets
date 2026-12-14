/**
 * Atelier Chess 华为账号登录与本地身份持久化服务（HarmonyOS Account Kit）
 * - 使用官方 @kit.AccountKit（LoginWithHuaweiIDRequest）：个人开发者免费可用、免短信验证码、免输入密码
 * - 前置校验 module.json5 client_id 与设备能力、防重复拉起并发锁、防 CSRF state 校验与系统账号状态离线同步
 * - 同时保留「游客试玩」兜底（适配模拟器或尚未在 AGC 后台创建应用/绑定证书指纹的调试阶段）
 */
import { authentication } from '@kit.AccountKit';
import { bundleManager, common } from '@kit.AbilityKit';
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
const KEY_ACCOUNT_RAW_ID = 'accountRawIdentity';
const KEY_ACCOUNT_RAW_ID_TYPE = 'accountRawIdentityType';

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
 * 生成 16 位十六进制稳定哈希用于联机服务端 userId（大幅降低碰撞概率且不暴露原始凭据）
 */
function deriveStableAccountHash(rawId: string): string {
  let h1 = 2166136261;
  let h2 = 374761393;
  for (let i = 0; i < rawId.length; i++) {
    const ch = rawId.charCodeAt(i);
    h1 ^= ch;
    h1 = Math.imul(h1, 16777619);
    h2 ^= (ch + i * 31);
    h2 = Math.imul(h2, 2246822519);
  }
  const part1 = (h1 >>> 0).toString(16).padStart(8, '0');
  const part2 = (h2 >>> 0).toString(16).padStart(8, '0');
  return `${part1}${part2}`;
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
      return '当前签名的证书指纹尚未在华为 AGC 后台登记（请在 AGC 录入调试/发布证书 SHA-256 指纹，或先用游客模式）';
    case 1001502002:
    case 1001502014:
      return '当前应用尚未在华为 AGC 后台开通华为账号登录服务（可先使用游客模式直接联机）';
    case 1001502003:
      return '华为账号配置参数无效（请检查 entry/src/main/module.json5 的 client_id 是否已填入 AGC 的 Client ID，或先用游客模式）';
    case 1001502005:
      return '华为账号服务网络连接异常，请检查网络后重试';
    case 1001502009:
      return '华为账号服务内部异常（请检查 AGC 应用配置与 client_id，稍后重试或先用游客模式）';
    case 1001500002:
      return '登录请求正在处理中，请稍候';
    case 1001500003:
    case 1001500004:
    case 1001500005:
      return '当前华为账号或区域暂不支持该授权方式，可先使用游客模式联机';
    case 401:
    case 12300002:
      return '华为账号登录参数校验失败，请检查应用配置后重试';
    case 801:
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
  private stateMutated: boolean = false;
  private signingIn: boolean = false;
  private rawIdentity: string = '';
  private rawIdentityType: 'union' | 'open' | '' = '';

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
        if (this.stateMutated) {
          this.persistCurrentStateToStore(store);
        } else {
          this.hydrateFromStore(store);
        }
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
      const savedRawId = (store.getSync(KEY_ACCOUNT_RAW_ID, '') as string).trim();
      const savedRawType = (store.getSync(KEY_ACCOUNT_RAW_ID_TYPE, '') as string).trim();
      const signedIn = provider !== 'none' && userId.length > 0;
      this.rawIdentity = signedIn && provider === 'huawei' ? savedRawId : '';
      this.rawIdentityType = (savedRawType === 'union' || savedRawType === 'open') ? savedRawType : '';
      AppStorage.setOrCreate<boolean>(KEY_ACCOUNT_SIGNED_IN, signedIn);
      AppStorage.setOrCreate<AccountProviderType>(KEY_ACCOUNT_PROVIDER, signedIn ? provider : 'none');
      AppStorage.setOrCreate<string>(KEY_ACCOUNT_USER_ID, signedIn ? userId : '');
      AppStorage.setOrCreate<string>(KEY_ACCOUNT_SHORT_TAG, signedIn ? (shortTag || derivePlayerShortTag(userId)) : '');
    } catch (_err) {
      this.writeDefaults();
    }
  }

  private persistCurrentStateToStore(store: preferences.Preferences): void {
    const provider = this.getProvider();
    const userId = this.getUserId();
    const shortTag = this.getShortTag();
    const signedIn = provider !== 'none' && userId.length > 0;
    try {
      store.putSync(KEY_ACCOUNT_PROVIDER, signedIn ? provider : 'none');
      store.putSync(KEY_ACCOUNT_USER_ID, signedIn ? userId : '');
      store.putSync(KEY_ACCOUNT_SHORT_TAG, signedIn ? shortTag : '');
      store.putSync(KEY_ACCOUNT_RAW_ID, signedIn && provider === 'huawei' ? this.rawIdentity : '');
      store.putSync(KEY_ACCOUNT_RAW_ID_TYPE, signedIn && provider === 'huawei' ? this.rawIdentityType : '');
      store.flush().catch(() => {});
    } catch (_err) {}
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
   * 检查 entry/src/main/module.json5 是否已配置有效的 AGC client_id
   */
  getConfiguredClientId(): string {
    try {
      const flags = bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_HAP_MODULE |
        bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_METADATA;
      const info = bundleManager.getBundleInfoForSelfSync(flags);
      const modules = info.hapModulesInfo ?? [];
      for (let i = 0; i < modules.length; i++) {
        const metas = modules[i].metadata ?? [];
        for (let j = 0; j < metas.length; j++) {
          if (metas[j].name === 'client_id') {
            const val = (metas[j].value ?? '').trim();
            if (val.length > 0 && !val.startsWith('$') && !val.includes('YOUR_')) {
              return val;
            }
          }
        }
      }
    } catch (_err) {
      // 预览器/单测环境无法查询 bundleInfo，放行给后续流程处理
      return 'unknown';
    }
    return '';
  }

  /**
   * 离线校验本机华为账号登录状态，若用户已在系统退出或切换账号则同步清除本地会话
   */
  async verifyHuaweiSessionIfNeeded(): Promise<void> {
    if (this.getProvider() !== 'huawei' || this.rawIdentity.length === 0) {
      return;
    }
    try {
      if (!canIUse('SystemCapability.AuthenticationServices.HuaweiID.Auth')) {
        return;
      }
      const provider = new authentication.HuaweiIDProvider();
      const idType = this.rawIdentityType === 'open'
        ? authentication.IdType.OPEN_ID
        : authentication.IdType.UNION_ID;
      const stateRes = await provider.getHuaweiIDState({
        idType: idType,
        idValue: this.rawIdentity
      });
      if (stateRes.state !== authentication.State.AUTHORIZED) {
        hilog.info(LOG_DOMAIN, LOG_TAG, 'System Huawei ID changed or signed out, clearing cached session');
        this.signOut();
      }
    } catch (_err) {
      // 设备不支持或系统服务暂不可用时保持静默
    }
  }

  /**
   * 调起鸿蒙系统级「华为账号登录」（免短信验证码、免填密码）
   */
  async signInWithHuaweiId(
    context: common.UIAbilityContext,
    forceLogin: boolean = true
  ): Promise<AccountSignInResult> {
    if (this.signingIn) {
      return {
        ok: false,
        provider: 'none',
        userId: '',
        shortTag: '',
        errorMessage: formatAccountKitError(1001500002),
        errorCode: 1001500002
      };
    }

    try {
      if (!canIUse('SystemCapability.AuthenticationServices.HuaweiID.Auth')) {
        return {
          ok: false,
          provider: 'none',
          userId: '',
          shortTag: '',
          errorMessage: formatAccountKitError(12300001),
          errorCode: 12300001
        };
      }
    } catch (_err) {}

    const clientId = this.getConfiguredClientId();
    if (clientId.length === 0) {
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'Missing client_id metadata in entry/src/main/module.json5');
      return {
        ok: false,
        provider: 'none',
        userId: '',
        shortTag: '',
        errorMessage: '未在 module.json5 配置华为 AGC 的 client_id（请在 AGC 创建应用、开通 Account Kit 并填入 Client ID 与证书指纹，或先使用游客模式直接联机）',
        errorCode: 1001502003
      };
    }

    this.signingIn = true;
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

      if (response.state && response.state !== stateToken) {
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
      const hasUnionId = credential?.unionID !== undefined && credential.unionID.length > 0;
      const rawIdentity = hasUnionId
        ? credential!.unionID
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
      const userId = `hw_${deriveStableAccountHash(rawIdentity)}`;
      this.rawIdentity = rawIdentity;
      this.rawIdentityType = hasUnionId ? 'union' : 'open';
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
      const code = typeof bizErr?.code === 'number' ? bizErr.code : -1;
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
    } finally {
      this.signingIn = false;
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
    const userId = `guest_${deriveStableAccountHash(seed)}`;
    this.rawIdentity = '';
    this.rawIdentityType = '';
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
    this.rawIdentity = '';
    this.rawIdentityType = '';
    this.saveAccountState('none', '', '');
    hilog.info(LOG_DOMAIN, LOG_TAG, 'Account signed out');
  }

  private saveAccountState(provider: AccountProviderType, userId: string, shortTag: string): void {
    this.stateMutated = true;
    const signedIn = provider !== 'none' && userId.length > 0;
    AppStorage.setOrCreate<boolean>(KEY_ACCOUNT_SIGNED_IN, signedIn);
    AppStorage.setOrCreate<AccountProviderType>(KEY_ACCOUNT_PROVIDER, signedIn ? provider : 'none');
    AppStorage.setOrCreate<string>(KEY_ACCOUNT_USER_ID, signedIn ? userId : '');
    AppStorage.setOrCreate<string>(KEY_ACCOUNT_SHORT_TAG, signedIn ? shortTag : '');

    if (!this.prefStore) {
      return;
    }
    this.persistCurrentStateToStore(this.prefStore);
  }
}

export const accountService: AccountService = new AccountService();

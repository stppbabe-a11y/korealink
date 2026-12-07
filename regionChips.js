// regionChips.js | "전국 + 17개 시·도"를 칩으로 모두 펼쳐 보여 줍니다.
import { h } from './dom.js';
import { t } from './i18n.js';
import { REGION_IDS } from './regions.js';


// 처음 열 때 선택할 지역: 주소에 지역이 있으면 그 지역, 아니면 항상 전국
export function initialRegion(raw) {
  if (raw === 'all') return '';
  if (REGION_IDS.includes(raw)) return raw;
  return '';
}

export function regionChips({ value = '', onChange } = {}) {
  let cur = value;
  const el = h('div', { class: 'chips-row region-chips', role: 'group', 'aria-label': t('region.label') });
  const paint = () => {
    const list = [
      { id: '', label: t('region.all') },
      ...REGION_IDS.map((id) => ({ id, label: t(`region.${id}`) })),
    ];
    el.replaceChildren(...list.map((r) => h('button', {
      class: `chip${r.id === cur ? ' active' : ''}`, type: 'button', 'aria-pressed': r.id === cur ? 'true' : 'false',
      onClick: () => { cur = r.id; paint(); onChange?.(cur); },
    }, r.label)));
  };
  paint();
  return { el, get: () => cur };
}

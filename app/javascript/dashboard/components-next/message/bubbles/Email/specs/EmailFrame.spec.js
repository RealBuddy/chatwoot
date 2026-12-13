import { mount } from '@vue/test-utils';
import EmailFrame from '../EmailFrame.vue';

const render = props => mount(EmailFrame, { props }).find('iframe');

describe('EmailFrame', () => {
  it('renders the email html inside a frame that cannot run scripts', () => {
    const frame = render({
      html: '<p style="color:red">Hola</p>',
      text: 'Hola',
    });

    expect(frame.attributes('sandbox')).not.toContain('allow-scripts');
    expect(frame.attributes('srcdoc')).toContain('Hola');
    expect(frame.attributes('srcdoc')).toContain('<base target="_blank">');
  });

  it('strips scripts and event handlers from the email html', () => {
    const srcdoc = render({
      html: '<p>Hi</p><script>alert(1)</script><img src="https://x.test/a.png" onerror="alert(2)">',
      text: 'Hi',
    }).attributes('srcdoc');

    expect(srcdoc).toContain('Hi');
    expect(srcdoc).not.toContain('<script');
    expect(srcdoc).not.toContain('onerror');
  });

  it('falls back to the plain text body', () => {
    const srcdoc = render({ html: '', text: 'Solo texto' }).attributes(
      'srcdoc'
    );

    expect(srcdoc).toContain('Solo texto');
  });

  it('keeps the class names Letter received', () => {
    const frame = render({ html: '<p>x</p>', className: 'letter-render' });

    expect(frame.classes()).toContain('letter-render');
  });
});
